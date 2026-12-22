require "test_helper"

# Hand-written unit tests for Import::Locations (see
# app/services/import/locations.rb) - backloaded onto an existing,
# hand-written model, not generator-produced (see
# .claude/plans/backload-copy-import.md). Location is :project-nested
# with no discipline at all (see app/models/location.rb's own comment),
# unlike every other importer, which always resolves a discipline.
class Import::LocationsTest < ActiveSupport::TestCase
  setup do
    @project = create(:project)
    @user = create(:user)
    @user.grant(Location.required_role, @project)
    @pundit_user = ApplicationPolicy::UserContext.new(@user, @project)
  end

  def build_batch(csv:, column_mapping:)
    create(:import_batch,
      user: @user, project: @project, discipline: nil,
      importer_key: "locations", original_filename: "locations.csv",
      file_data: csv, column_mapping: column_mapping)
  end

  def default_mapping
    { "Name" => "name", "Description" => "description",
      "Exposure" => "exposure", "Corrosivity" => "corrosivity" }
  end

  test "resolves a valid row against the project fixed by the URL" do
    csv = "Name,Description,Exposure,Corrosivity\nPump House,Main pump house,outdoor_exposed,c4\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Locations.new(batch).dry_run_rows(pundit_user: @pundit_user)

    assert_equal 1, rows.size
    assert rows.all?(&:valid?), rows.flat_map(&:error_messages).join(", ")
    assert_equal @project, rows.first.record.project
  end

  test "a spreadsheet-cased enum value still coerces to the correct enum key" do
    csv = "Name,Description,Exposure,Corrosivity\nPump House,Main pump house,Outdoor Exposed,C4\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Locations.new(batch).dry_run_rows(pundit_user: @pundit_user)

    assert rows.all?(&:valid?), rows.flat_map(&:error_messages).join(", ")
    assert_equal "outdoor_exposed", rows.first.record.exposure
    assert_equal "c4", rows.first.record.corrosivity
  end

  test "authorize! rejects a user without the required role on the project" do
    other_user = create(:user)
    other_pundit_user = ApplicationPolicy::UserContext.new(other_user, @project)
    csv = "Name,Description,Exposure,Corrosivity\nPump House,Main pump house,outdoor_exposed,c4\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    assert_raises(Pundit::NotAuthorizedError) { Import::Locations.new(batch).dry_run_rows(pundit_user: other_pundit_user) }
  end

  test "commit persists the location" do
    csv = "Name,Description,Exposure,Corrosivity\nPump House,Main pump house,outdoor_exposed,c4\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)
    importer = Import::Locations.new(batch)
    rows = importer.dry_run_rows(pundit_user: @pundit_user)

    assert_difference("Location.count", 1) do
      Import::Committer.new(importer: importer, rows: rows, partial: false).call
    end

    location = Location.find_by!(project: @project, name: "Pump House")
    assert_equal "outdoor_exposed", location.exposure
    assert_equal "c4", location.corrosivity
  end
end
