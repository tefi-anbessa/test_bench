require "test_helper"

class Import::CablesTest < ActiveSupport::TestCase
  setup do
    @project = create(:project)
    @electrical = @project.disciplines.find_by!(name: "Electrical")
    @user = create(:user)
    @user.grant(:designer, @electrical)
    @pundit_user = ApplicationPolicy::UserContext.new(@user, @project)
    @cable_type = create(:electrical_cable_type, discipline: @electrical)
  end

  HEADERS = "Tag,Cable Type,Route Length,From Type,From,To Type,To"

  def orphaned_tag(serial: 1)
    create(:tag, :unique_tag, discipline: @electrical, prefix: "W", serial: serial, suffix: "", tagable_type: "Cable")
  end

  def circuit(serial: 1)
    @switchboard ||= create(:electrical_switchboard, discipline: @electrical)
    @switchboard.circuits.create!(serial: serial)
  end

  def demand
    motor = create(:electrical_motor, discipline: @electrical)
    create(:electrical_demand, demandable: motor)
  end

  def build_batch(csv:, column_mapping: default_mapping)
    create(:import_batch,
      user: @user, project: @project, discipline: @electrical,
      original_filename: "cables.csv", file_data: csv, column_mapping: column_mapping)
  end

  def default_mapping
    { "Tag" => "full_tag", "Cable Type" => "cable_type_code", "Route Length" => "route_length",
      "From Type" => "from_type", "From" => "from_reference", "To Type" => "to_type", "To" => "to_reference" }
  end

  def dry_run(csv)
    Import::Cables.new(build_batch(csv: csv)).dry_run_rows(pundit_user: @pundit_user)
  end

  test "resolves the cable type by code and a circuit and load by long label" do
    tag = orphaned_tag
    from = circuit
    to = demand
    rows = dry_run("#{HEADERS}\n#{tag.full_tag},#{@cable_type.code},12.5,Circuit,#{from.long_label},Load,#{to.long_label}\n")

    assert rows.first.valid?, rows.first.error_messages.join(", ")
    cable = rows.first.record
    assert_equal @cable_type, cable.cable_type
    assert_equal 12.5, cable.route_length.to_f
    assert_equal from, cable.from
    assert_equal to, cable.to
  end

  test "types are accepted as a translated model name in any locale or as a class name" do
    tag = orphaned_tag
    from = circuit
    to = demand
    circuit_name = I18n.with_locale(:km) { Electrical::Circuit.model_name.human }
    rows = dry_run("#{HEADERS}\n#{tag.full_tag},#{@cable_type.code},,#{circuit_name},#{from.long_label},Electrical::Demand,#{to.label}\n")

    assert rows.first.valid?, rows.first.error_messages.join(", ")
    assert_equal from, rows.first.record.from
    assert_equal to, rows.first.record.to
  end

  test "a cable type code matching several cable types uses the lowest id" do
    duplicate = create(:electrical_cable_type, discipline: @electrical)
    duplicate.update_column(:code, @cable_type.code)
    rows = dry_run("#{HEADERS}\n#{orphaned_tag.full_tag},#{@cable_type.code},,,,,\n")

    assert rows.first.valid?, rows.first.error_messages.join(", ")
    assert_equal [@cable_type.id, duplicate.id].min, rows.first.record.cable_type_id
  end

  test "a cable type code from another discipline is not found" do
    other = create(:electrical_cable_type, discipline: create(:project).disciplines.find_by!(name: "Electrical"))
    other.update_column(:code, "ZZ-999")
    rows = dry_run("#{HEADERS}\n#{orphaned_tag.full_tag},ZZ-999,,,,,\n")

    refute rows.first.valid?
    assert_includes rows.first.error_messages, I18n.t("import.cables.cable_type_not_found", code: "ZZ-999")
  end

  test "an unknown connection type is a row error" do
    rows = dry_run("#{HEADERS}\n#{orphaned_tag.full_tag},#{@cable_type.code},,Pump,X,,\n")

    refute rows.first.valid?
    types = Cable.safe_connection_types.map { |type| type.constantize.model_name.human }.join(", ")
    assert_includes rows.first.error_messages, I18n.t("import.cables.connection_type_unknown",
      column: Cable.human_attribute_name(:from_type), value: "Pump", types: types)
  end

  test "a connection reference that isn't found is a row error" do
    circuit
    reference = "#{@switchboard.long_label}-#09"
    rows = dry_run("#{HEADERS}\n#{orphaned_tag.full_tag},#{@cable_type.code},,Circuit,#{reference},,\n")

    refute rows.first.valid?
    assert_includes rows.first.error_messages, I18n.t("import.cables.connection_not_found",
      model: Electrical::Circuit.model_name.human, reference: reference)
  end

  test "a type without a reference, or a reference without a type, is a row error" do
    rows = dry_run("#{HEADERS}\n#{orphaned_tag.full_tag},#{@cable_type.code},,Circuit,,,#{demand.long_label}\n")

    refute rows.first.valid?
    assert_includes rows.first.error_messages, I18n.t("import.cables.connection_incomplete",
      given: Cable.human_attribute_name(:from_type), missing: Cable.human_attribute_name(:from))
    assert_includes rows.first.error_messages, I18n.t("import.cables.connection_incomplete",
      given: Cable.human_attribute_name(:to), missing: Cable.human_attribute_name(:to_type))
  end

  test "a circuit already fed by a saved cable is a row error" do
    from = circuit
    create(:cable, discipline: @electrical, cable_type: @cable_type, from: from)
    rows = dry_run("#{HEADERS}\n#{orphaned_tag.full_tag},#{@cable_type.code},,Circuit,#{from.long_label},,\n")

    refute rows.first.valid?
    assert_includes rows.first.error_messages, Cable.new.errors.full_message(:from_id, I18n.t("errors.messages.taken"))
  end

  test "two rows connecting the same circuit is a row error on the second" do
    from = circuit
    line = "#{@cable_type.code},,Circuit,#{from.long_label},,"
    rows = dry_run("#{HEADERS}\n#{orphaned_tag(serial: 1).full_tag},#{line}\n#{orphaned_tag(serial: 2).full_tag},#{line}\n")

    assert rows.first.valid?, rows.first.error_messages.join(", ")
    refute rows.second.valid?
    assert_includes rows.second.error_messages, Cable.new.errors.full_message(:from_id, I18n.t("errors.messages.taken"))
  end

  test "committing creates the cable, connected, and links the tag" do
    tag = orphaned_tag
    from = circuit
    to = demand
    importer = Import::Cables.new(build_batch(
      csv: "#{HEADERS}\n#{tag.full_tag},#{@cable_type.code},20,Circuit,#{from.long_label},Load,#{to.long_label}\n"))
    rows = importer.dry_run_rows(pundit_user: @pundit_user)

    assert_difference("Cable.count", 1) do
      Import::Committer.new(importer: importer, rows: rows, partial: false).call
    end
    cable = tag.reload.tagable
    assert_instance_of Cable, cable
    assert_equal from, cable.from
    assert_equal to, cable.to
  end

  test "a cable export imports back" do
    tag = orphaned_tag
    cable = create(:cable, tag: tag, cable_type: @cable_type, from: circuit, to: demand)
    row = cable.export_row
    xlsx = I18n.with_locale(:th) { Export::Spreadsheet.new(model_class: Cable, rows: [row], summary: []).to_xlsx }
    cable.delete
    tag.update_column(:tagable_id, nil)

    batch = create(:import_batch, user: @user, project: @project, discipline: @electrical,
      importer_key: "cables", original_filename: "cables.xlsx", file_data: xlsx)
    importer = Import::Cables.new(batch)
    batch.update!(column_mapping: importer.column_mapper.suggested_mapping.compact)
    rows = importer.dry_run_rows(pundit_user: @pundit_user)

    assert rows.first.valid?, rows.first.error_messages.join(", ")
    assert_equal row["from"], rows.first.record.from.long_label
    assert_equal row["to"], rows.first.record.to.long_label
    assert_equal @cable_type, rows.first.record.cable_type
  end
end
