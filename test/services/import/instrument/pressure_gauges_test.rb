require "test_helper"

# Starter tests for Import::Instrument::PressureGauges (see
# app/services/import/instrument/pressure_gauges.rb). Mirrors
# Import::Electrical::Motors' own hand-written tests structurally - the
# generic tag-resolution/authorize!/commit mechanics are Import::TagableBase's
# own, already covered exhaustively by test/services/import/electrical/motors_test.rb.
class Instrument::PressureGaugesTest < ActiveSupport::TestCase
  setup do
    @project = create(:project)
    # Project creation auto-creates the standard set of disciplines (see
    # Discipline.create_all_for_project) - find and configure one rather
    # than creating a new one.
    @instrument = @project.disciplines.find_by!(name: "Instrument")
    @user = create(:user)
    @user.grant(:designer, @instrument)
    @pundit_user = ApplicationPolicy::UserContext.new(@user, @project)
  end

  # An existing, persisted, unassigned tag of the right type - as if
  # bulk-imported via Import::Tags already, with tagable_type set and
  # deliberately left unassigned for this importer to attach to.
  def orphaned_tag(prefix: "PG", serial: 1)
    create(:tag, :unique_tag, discipline: @instrument, prefix: prefix, serial: serial, suffix: "", tagable_type: "Instrument::PressureGauge")
  end

  def build_batch(csv:, column_mapping:)
    create(:import_batch,
      user: @user, project: @project, discipline: @instrument,
      original_filename: "pressure_gauges.csv", file_data: csv, column_mapping: column_mapping)
  end

  def default_mapping
    { "Tag" => "full_tag", "Measurement Type" => "measurement_type", "Range Min" => "range_min", "Range Max" => "range_max" }
  end

  test "resolves an existing, unassigned, correctly-typed tag by bare full_tag" do
    tag = orphaned_tag
    csv = "Tag,Measurement Type,Range Min,Range Max\n#{tag.full_tag},positive_pressure,0,10\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    importer = Import::Instrument::PressureGauges.new(batch)
    rows = importer.dry_run_rows(pundit_user: @pundit_user)

    assert_equal 1, rows.size
    assert rows.all?(&:valid?), rows.flat_map(&:error_messages).join(", ")
  end

  test "a spreadsheet-cased enum value still coerces to the correct enum key" do
    tag = orphaned_tag
    csv = "Tag,Measurement Type,Range Min,Range Max\n#{tag.full_tag},Positive Pressure,0,10\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Instrument::PressureGauges.new(batch).dry_run_rows(pundit_user: @pundit_user)

    assert rows.all?(&:valid?), rows.flat_map(&:error_messages).join(", ")
    assert_equal "positive_pressure", rows.first.record.measurement_type
  end

  test "tag not found is a hard per-row error" do
    csv = "Tag,Measurement Type,Range Min,Range Max\nNOPE9999,positive_pressure,0,10\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Instrument::PressureGauges.new(batch).dry_run_rows(pundit_user: @pundit_user)
    refute rows.first.valid?
    assert_includes rows.first.error_messages, I18n.t("import.tagable.tag_not_found", tag: "NOPE9999")
  end

  test "a tag already assigned to another tagable is a hard per-row error" do
    tag = orphaned_tag
    create(:instrument_pressure_gauge, tag: tag)
    csv = "Tag,Measurement Type,Range Min,Range Max\n#{tag.full_tag},positive_pressure,0,10\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Instrument::PressureGauges.new(batch).dry_run_rows(pundit_user: @pundit_user)
    refute rows.first.valid?
    assert_includes rows.first.error_messages, I18n.t("import.tagable.tag_already_assigned", tag: tag.full_tag, model: Instrument::PressureGauge.model_name.human)
  end

  test "authorize! rejects a user without a role on the resolved tag's discipline" do
    tag = orphaned_tag
    other_user = create(:user)
    other_pundit_user = ApplicationPolicy::UserContext.new(other_user, @project)
    csv = "Tag,Measurement Type,Range Min,Range Max\n#{tag.full_tag},positive_pressure,0,10\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    assert_raises(Pundit::NotAuthorizedError) { Import::Instrument::PressureGauges.new(batch).dry_run_rows(pundit_user: other_pundit_user) }
  end

  test "commit links the tagable to the resolved tag" do
    tag = orphaned_tag
    csv = "Tag,Measurement Type,Range Min,Range Max\n#{tag.full_tag},positive_pressure,0,10\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)
    importer = Import::Instrument::PressureGauges.new(batch)
    rows = importer.dry_run_rows(pundit_user: @pundit_user)

    Import::Committer.new(importer: importer, rows: rows, partial: false).call

    tag.reload
    assert_equal "Instrument::PressureGauge", tag.tagable_type
    assert tag.tagable_id.present?
  end
end
