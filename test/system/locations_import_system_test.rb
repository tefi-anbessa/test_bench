require "application_system_test_case"
require "helpers/test_setup_helpers"

# Backloaded onto an existing, hand-written model, not generator-produced
# (see .claude/plans/backload-copy-import.md) - mirrors
# DocTypesImportSystemTest's own shape. Location is :project-nested with
# no discipline at all (see app/models/location.rb's own comment).
class LocationsImportSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers
  include Warden::Test::Helpers
  include TestSetupHelpers

  setup do
    setup_projects_and_users
    @accredited_user = create(:user)
    @accredited_user.grant(Location.required_role, @project)
  end

  test "uploading and committing a locations import creates the location" do
    sign_in @accredited_user
    ApplicationController.any_instance.stubs(:current_project).returns(@project)

    visit import_project_locations_path(@project)
    attach_file "file", Rails.root.join("test/fixtures/files/import/locations.csv")
    click_button I18n.t("import.upload_form.submit")

    assert_current_path %r{/import/batches/\d+}
    assert_selector "select[name='column_mapping[Name]']"
    click_button I18n.t("import.batches.mapping.submit")

    assert_text I18n.t("import.batches.review.all_valid", count: 1)
    click_button I18n.t("import.batches.review.commit")

    assert_current_path project_locations_path(@project)
    location = Location.find_by!(project: @project, name: "Pump House")
    assert_equal "outdoor_exposed", location.exposure
    assert_equal "c4", location.corrosivity
  end
end
