# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
require "helpers/export_test_helper"

# Spreadsheet export of the documents index, for one discipline or the
# whole project - see app/controllers/concerns/exportable_resource.rb. The
# export of one document's own content is in
# document_content_exports_test.rb.
class DocumentsExportTest < ActionController::TestCase
  tests DocumentsController
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers
  include ExportTestHelper

  setup do
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
    @mechanical = @project.disciplines.find_by!(name: "Mechanical")
    @sld = create(:doc_type, discipline: @discipline, code: "SLD")
    @spec = create(:doc_type, discipline: @discipline, code: "SPC")
    @diagram = create(:document, doc_type: @sld, title: "Site Distribution")
    @specification = create(:document, doc_type: @spec, title: "Cable Specification")
    @pump_list = create(:document, discipline: @mechanical, title: "Pump List")
    create(:document, discipline: @other_discipline)
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  test "a discipline's export has its own documents only" do
    sign_in_and_set_project(@team_member, @project)
    get :export, params: { discipline_id: @discipline.id, format: :xlsx }
    assert_response :success
    assert_equal [@diagram.doc_number, @specification.doc_number].sort, exported_first_column.sort
  end

  test "the project-wide export has every discipline's documents, and no other project's" do
    sign_in_and_set_project(@team_member, @project)
    get :export, params: { project_id: @project.id, format: :xlsx }
    assert_response :success
    assert_equal [@diagram.doc_number, @specification.doc_number, @pump_list.doc_number].sort,
      exported_first_column.sort
  end

  test "revision is the latest issue's revision code, blank before the first" do
    create(:issue, document: @diagram, revision_code: "A")
    latest = create(:issue, document: @diagram, revision_code: "B")
    sign_in_and_set_project(@team_member, @project)
    get :export, params: { discipline_id: @discipline.id, format: :xlsx }
    headings, *rows = exported_sheets.values.first
    revisions = rows.to_h { |row| [row.first, headings.zip(row).to_h[Document.human_attribute_name(:revision)]] }
    assert_equal latest.revision_code, revisions[@diagram.doc_number]
    assert_nil revisions[@specification.doc_number]
  end

  test "group_by doc_type gives a sheet per document type" do
    sign_in_and_set_project(@team_member, @project)
    get :export, params: { discipline_id: @discipline.id, group_by: "doc_type", format: :xlsx }
    assert_equal ["SLD", "SPC", I18n.t("exports.summary.sheet")], exported_sheets.keys
  end

  test "the index's search filters the export" do
    sign_in_and_set_project(@team_member, @project)
    get :export, params: { discipline_id: @discipline.id, q: { title_cont: "Cable" }, format: :xlsx }
    assert_equal [@specification.doc_number], exported_first_column
  end

  test "a user with no role in the project can't export" do
    sign_in_and_set_project(@regular_user, @project)
    get :export, params: { discipline_id: @discipline.id, format: :xlsx }
    assert_response :conflict
  end
end
