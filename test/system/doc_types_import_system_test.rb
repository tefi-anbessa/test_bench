require "application_system_test_case"
require "helpers/test_setup_helpers"

# Backloaded onto an existing, hand-written model, not generator-produced
# (see .claude/plans/backload-copy-import.md) - mirrors
# Electrical::MotorsImportSystemTest's own shape, the reference tagable
# importer's system test.
class DocTypesImportSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers
  include Warden::Test::Helpers
  include TestSetupHelpers

  setup do
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
    setup_accredited_users(:data_controller)
    @strategy = create(:compliance_strategy, code: "STD", name: "Standard")
  end

  test "uploading and committing a doc types import creates the doc type" do
    sign_in @accredited_user
    ApplicationController.any_instance.stubs(:current_project).returns(@project)

    visit import_discipline_doc_types_path(@discipline)
    attach_file "file", Rails.root.join("test/fixtures/files/import/doc_types.csv")
    click_button I18n.t("import.upload_form.submit")

    assert_current_path %r{/import/batches/\d+}
    assert_selector "select[name='column_mapping[Code]']"
    click_button I18n.t("import.batches.mapping.submit")

    assert_text I18n.t("import.batches.review.all_valid", count: 1)
    click_button I18n.t("import.batches.review.commit")

    assert_current_path discipline_doc_types_path(@discipline)
    doc_type = DocType.find_by!(discipline: @discipline, code: "SCH")
    assert_equal "file", doc_type.storage_type
    assert_equal @strategy, doc_type.compliance_strategy
  end
end
