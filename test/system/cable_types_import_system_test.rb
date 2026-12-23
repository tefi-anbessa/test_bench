require "application_system_test_case"
require "helpers/test_setup_helpers"

# Backloaded onto an existing, hand-written model, not generator-produced
# (see .claude/plans/backload-copy-import.md) - mirrors
# Electrical::MotorsImportSystemTest's own shape, the reference tagable
# importer's system test.
class CableTypesImportSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers
  include Warden::Test::Helpers
  include TestSetupHelpers

  setup do
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
    @accredited_user = create(:user)
    @accredited_user.grant(:custodian, @discipline)
  end

  test "uploading and committing a cable types import creates the cable type with a blank detail" do
    sign_in @accredited_user
    ApplicationController.any_instance.stubs(:current_project).returns(@project)

    visit import_discipline_cable_types_path(@discipline)
    attach_file "file", Rails.root.join("test/fixtures/files/import/cable_types.csv")
    click_button I18n.t("import.upload_form.submit")

    assert_current_path %r{/import/batches/\d+}
    assert_selector "select[name='column_mapping[Primary Role]']"
    click_button I18n.t("import.batches.mapping.submit")

    assert_text I18n.t("import.batches.review.all_valid", count: 1)
    click_button I18n.t("import.batches.review.commit")

    assert_current_path discipline_cable_types_path(@discipline)
    cable_type = CableType.find_by!(discipline: @discipline, groups: 3)
    assert_instance_of Electrical::CableTypeDetail, cable_type.detail
  end
end
