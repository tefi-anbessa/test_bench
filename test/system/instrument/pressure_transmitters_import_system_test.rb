require "application_system_test_case"
require "helpers/test_setup_helpers"

module Instrument
  # Mirrors Electrical::MotorsImportSystemTest's own shape, the reference
  # tagable importer's system test.
  class PressureTransmittersImportSystemTest < ApplicationSystemTestCase
    include Devise::Test::IntegrationHelpers
    include Warden::Test::Helpers
    include TestSetupHelpers

    setup do
      setup_projects_and_users
      setup_disciplines(name: "Instrument")
      setup_accredited_users(:designer)
      @unassigned_tag = create(:tag, :unique_tag, discipline: @discipline, prefix: "PT", suffix: "",
        tagable_type: "Instrument::PressureTransmitter")
    end

    test "uploading and committing a pressure transmitter import attaches to the existing unassigned tag" do
      sign_in @accredited_user
      ApplicationController.any_instance.stubs(:current_project).returns(@project)

      visit import_discipline_tagables_path(@discipline, tagable_type: "Instrument::PressureTransmitter")
      attach_file "file", Rails.root.join("test/fixtures/files/import/pressure_transmitters.csv")
      click_button I18n.t("import.upload_form.submit")

      assert_current_path %r{/import/batches/\d+}
      assert_selector "select[name='column_mapping[Tag]']"
      click_button I18n.t("import.batches.mapping.submit")

      assert_text I18n.t("import.batches.review.all_valid", count: 1)
      click_button I18n.t("import.batches.review.commit")

      assert_current_path discipline_tagables_path(@discipline, tagable_type: "Instrument::PressureTransmitter")
      @unassigned_tag.reload
      assert_equal "Instrument::PressureTransmitter", @unassigned_tag.tagable_type
      assert @unassigned_tag.tagable_id.present?
      assert_equal "positive_pressure", @unassigned_tag.tagable.measurement_type
    end
  end
end
