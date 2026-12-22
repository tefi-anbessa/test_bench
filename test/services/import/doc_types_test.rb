require "test_helper"

# Hand-written unit tests for Import::DocTypes (see
# app/services/import/doc_types.rb) - backloaded onto an existing,
# hand-written model, not generator-produced (see
# .claude/plans/backload-copy-import.md).
class Import::DocTypesTest < ActiveSupport::TestCase
  setup do
    @project = create(:project)
    @electrical = @project.disciplines.find_by!(name: "Electrical")
    @strategy = create(:compliance_strategy, code: "STD")
    @user = create(:user)
    @user.grant(:data_controller, @electrical)
    @pundit_user = ApplicationPolicy::UserContext.new(@user, @project)
  end

  def build_batch(csv:, column_mapping:)
    create(:import_batch,
      user: @user, project: @project, discipline: @electrical,
      importer_key: "doc_types", original_filename: "doc_types.csv",
      file_data: csv, column_mapping: column_mapping)
  end

  def default_mapping
    { "Code" => "code", "Name" => "name", "Storage Type" => "storage_type", "Compliance Strategy" => "compliance_strategy" }
  end

  test "resolves a valid row against the discipline fixed by the URL" do
    csv = "Code,Name,Storage Type,Compliance Strategy\nSCH,Schematic,file,STD\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::DocTypes.new(batch).dry_run_rows(pundit_user: @pundit_user)

    assert_equal 1, rows.size
    assert rows.all?(&:valid?), rows.flat_map(&:error_messages).join(", ")
    assert_equal @electrical, rows.first.record.discipline
    assert_equal @strategy, rows.first.record.compliance_strategy
  end

  test "a spreadsheet-cased enum value still coerces to the correct enum key" do
    csv = "Code,Name,Storage Type,Compliance Strategy\nSCH,Schematic,File,STD\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::DocTypes.new(batch).dry_run_rows(pundit_user: @pundit_user)

    assert rows.all?(&:valid?), rows.flat_map(&:error_messages).join(", ")
    assert_equal "file", rows.first.record.storage_type
  end

  test "an unresolvable compliance strategy is a hard per-row error" do
    csv = "Code,Name,Storage Type,Compliance Strategy\nSCH,Schematic,file,NOPE\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::DocTypes.new(batch).dry_run_rows(pundit_user: @pundit_user)
    refute rows.first.valid?
    assert_match "not found", rows.first.error_messages.join
  end

  test "a blank compliance strategy cell is a hard per-row error, not a guess" do
    csv = "Code,Name,Storage Type,Compliance Strategy\nSCH,Schematic,file,\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::DocTypes.new(batch).dry_run_rows(pundit_user: @pundit_user)
    refute rows.first.valid?
    assert_match "No compliance strategy", rows.first.error_messages.join
  end

  test "authorize! rejects a user without the required role on the discipline" do
    other_user = create(:user)
    other_pundit_user = ApplicationPolicy::UserContext.new(other_user, @project)
    csv = "Code,Name,Storage Type,Compliance Strategy\nSCH,Schematic,file,STD\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    assert_raises(Pundit::NotAuthorizedError) { Import::DocTypes.new(batch).dry_run_rows(pundit_user: other_pundit_user) }
  end

  test "commit persists the doc type" do
    csv = "Code,Name,Storage Type,Compliance Strategy\nSCH,Schematic,file,STD\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)
    importer = Import::DocTypes.new(batch)
    rows = importer.dry_run_rows(pundit_user: @pundit_user)

    assert_difference("DocType.count", 1) do
      Import::Committer.new(importer: importer, rows: rows, partial: false).call
    end

    doc_type = DocType.find_by!(discipline: @electrical, name: "Schematic")
    assert_equal "file", doc_type.storage_type
    assert_equal @strategy, doc_type.compliance_strategy
  end
end
