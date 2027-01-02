require "test_helper"

# Hand-written unit tests for Import::CableTypes (see
# app/services/import/cable_types.rb) - backloaded onto an existing,
# hand-written model, not generator-produced (see
# .claude/plans/backload-copy-import.md).
class Import::CableTypesTest < ActiveSupport::TestCase
  setup do
    @project = create(:project)
    @electrical = @project.disciplines.find_by!(name: "Electrical")
    @user = create(:user)
    @user.grant(:custodian, @electrical)
    @pundit_user = ApplicationPolicy::UserContext.new(@user, @project)
  end

  def build_batch(csv:, column_mapping:)
    create(:import_batch,
      user: @user, project: @project, discipline: @electrical,
      importer_key: "cable_types", original_filename: "cable_types.csv",
      file_data: csv, column_mapping: column_mapping)
  end

  def default_mapping
    {
      "Primary Role" => "primary_role", "Construction" => "construction",
      "Conductor Material" => "conductor_material", "Groups" => "groups", "CSA" => "csa"
    }
  end

  test "resolves a valid row and builds the discipline's own blank detail" do
    csv = "Primary Role,Construction,Conductor Material,Groups,CSA\npower_distribution,core,Cu,3,2.5\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::CableTypes.new(batch).dry_run_rows(pundit_user: @pundit_user)

    assert_equal 1, rows.size
    assert rows.all?(&:valid?), rows.flat_map(&:error_messages).join(", ")
    assert_equal @electrical, rows.first.record.discipline
    assert_instance_of Electrical::CableTypeDetail, rows.first.record.detail
  end

  test "a spreadsheet-cased enum value still coerces to the correct enum key" do
    csv = "Primary Role,Construction,Conductor Material,Groups,CSA\nPower Distribution,Core,Cu,3,2.5\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::CableTypes.new(batch).dry_run_rows(pundit_user: @pundit_user)

    assert rows.all?(&:valid?), rows.flat_map(&:error_messages).join(", ")
    assert_equal "power_distribution", rows.first.record.primary_role
    assert_equal "core", rows.first.record.construction
  end

  # conductor_material's own enum keys are fixed-case abbreviations ("Cu"/
  # "Al") - confirms the passthrough coercer doesn't mangle a correctly-cased
  # value (see Import::CableTypes#column_definitions's own comment on this).
  test "a fixed-case enum value is passed through unchanged" do
    csv = "Primary Role,Construction,Conductor Material,Groups,CSA\npower_distribution,core,Cu,3,2.5\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::CableTypes.new(batch).dry_run_rows(pundit_user: @pundit_user)

    assert rows.all?(&:valid?), rows.flat_map(&:error_messages).join(", ")
    assert_equal "Cu", rows.first.record.conductor_material
  end

  test "authorize! rejects a user without the required role on the discipline" do
    other_user = create(:user)
    other_pundit_user = ApplicationPolicy::UserContext.new(other_user, @project)
    csv = "Primary Role,Construction,Conductor Material,Groups,CSA\npower_distribution,core,Cu,3,2.5\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    assert_raises(Pundit::NotAuthorizedError) { Import::CableTypes.new(batch).dry_run_rows(pundit_user: other_pundit_user) }
  end

  test "commit persists the cable type with its blank discipline-typed detail" do
    csv = "Primary Role,Construction,Conductor Material,Groups,CSA\npower_distribution,core,Cu,3,2.5\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)
    importer = Import::CableTypes.new(batch)
    rows = importer.dry_run_rows(pundit_user: @pundit_user)

    assert_difference("CableType.count", 1) do
      Import::Committer.new(importer: importer, rows: rows, partial: false).call
    end

    cable_type = CableType.find_by!(discipline: @electrical, groups: 3)
    assert_instance_of Electrical::CableTypeDetail, cable_type.detail
  end

  test "the jsonb columns take JSON text for an object or array, as an export writes it" do
    csv = "Primary Role,Construction,Conductor Material,Groups,CSA,Environment Protection,Applicable Standard\n" \
      "power_distribution,core,Cu,3,2.5,\"{\"\"water penetration\"\":\"\"protected\"\"}\",\"[\"\"IEC 60331\"\"]\"\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping.merge(
      "Environment Protection" => "environment_protection", "Applicable Standard" => "applicable_standard"))

    row = Import::CableTypes.new(batch).dry_run_rows(pundit_user: @pundit_user).first

    assert row.valid?, row.error_messages.join(", ")
    assert_equal({ "water penetration" => "protected" }, row.record.environment_protection)
    assert_equal ["IEC 60331"], row.record.applicable_standard
  end

  test "a jsonb cell that isn't JSON for an object or array is a row error" do
    csv = "Primary Role,Construction,Conductor Material,Groups,CSA,Environment Protection\n" \
      "power_distribution,core,Cu,3,2.5,termite resistant\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping.merge("Environment Protection" => "environment_protection"))

    row = Import::CableTypes.new(batch).dry_run_rows(pundit_user: @pundit_user).first

    refute row.valid?
    expected = CableType.new.errors.full_message(:environment_protection, I18n.t("errors.messages.invalid"))
    assert_includes row.error_messages, expected
  end
end
