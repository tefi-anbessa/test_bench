require "application_system_test_case"
require "helpers/test_setup_helpers"

module Electrical
  # Mirrors Electrical::MotorsImportSystemTest's own shape, the reference
  # tagable importer's system test.
  class HeatersImportSystemTest < ApplicationSystemTestCase
    include Devise::Test::IntegrationHelpers
    include Warden::Test::Helpers
    include TestSetupHelpers

    setup do
      setup_projects_and_users
      setup_disciplines(name: "Electrical")
      setup_accredited_users(:designer)
      @unassigned_tag = create(:tag, :unique_tag, discipline: @discipline, prefix: "HTR", suffix: "",
        tagable_type: "Electrical::Heater")
    end

    test "uploading and committing a heater import attaches to the existing unassigned tag" do
      sign_in @accredited_user
      ApplicationController.any_instance.stubs(:current_project).returns(@project)

      visit import_discipline_tagables_path(@discipline, tagable_type: "Electrical::Heater")
      attach_file "file", Rails.root.join("test/fixtures/files/import/heaters.csv")
      click_button I18n.t("import.upload_form.submit")

      assert_current_path %r{/import/batches/\d+}
      assert_selector "select[name='column_mapping[Tag]']"
      click_button I18n.t("import.batches.mapping.submit")

      assert_text I18n.t("import.batches.review.all_valid", count: 1)
      click_button I18n.t("import.batches.review.commit")

      assert_current_path discipline_tagables_path(@discipline, tagable_type: "Electrical::Heater")
      @unassigned_tag.reload
      assert_equal "Electrical::Heater", @unassigned_tag.tagable_type
      assert @unassigned_tag.tagable_id.present?
      assert_equal "immersion", @unassigned_tag.tagable.heater_type
    end
  end
end
