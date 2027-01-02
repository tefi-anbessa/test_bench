require "application_system_test_case"
require "helpers/test_setup_helpers"

# Mirrors Electrical::MotorsImportSystemTest's own shape, the reference
# tagable importer's system test, starting from the cables index's own
# Import menu.
class CablesImportSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers
  include Warden::Test::Helpers
  include TestSetupHelpers

  setup do
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
    setup_accredited_users(:designer)
    @cable_type = create(:electrical_cable_type, discipline: @discipline)
    @cable_type.update_column(:code, "PD-001")
    @unassigned_tag = create(:tag, :unique_tag, discipline: @discipline, prefix: "W", serial: 1, suffix: "",
      tagable_type: "Cable")
  end

  test "importing cables from the index's Import menu attaches to the existing unassigned tag" do
    sign_in @accredited_user
    ApplicationController.any_instance.stubs(:current_project).returns(@project)

    visit discipline_tagables_path(@discipline, tagable_type: "Cable")
    find("button.dropdown-toggle", text: I18n.t("actions.import")).click
    click_link I18n.t("actions.import_from_file")

    assert_current_path import_discipline_tagables_path(@discipline, tagable_type: "Cable")
    attach_file "file", Rails.root.join("test/fixtures/files/import/cables.csv")
    click_button I18n.t("import.upload_form.submit")

    assert_current_path %r{/import/batches/\d+}
    assert_selector "select[name='column_mapping[Cable Type]']"
    click_button I18n.t("import.batches.mapping.submit")

    assert_text I18n.t("import.batches.review.all_valid", count: 1)
    click_button I18n.t("import.batches.review.commit")

    assert_current_path discipline_tagables_path(@discipline, tagable_type: "Cable")
    cable = @unassigned_tag.reload.tagable
    assert_instance_of Cable, cable
    assert_equal @cable_type, cable.cable_type
    assert_equal 25.5, cable.route_length.to_f
  end
end
