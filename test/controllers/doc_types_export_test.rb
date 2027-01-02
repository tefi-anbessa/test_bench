# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
require "helpers/export_test_helper"

# Spreadsheet export of the doc types index, for one discipline or the
# whole project - see app/controllers/concerns/exportable_resource.rb.
class DocTypesExportTest < ActionController::TestCase
  tests DocTypesController
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers
  include ExportTestHelper

  setup do
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
    @mechanical = @project.disciplines.find_by!(name: "Mechanical")
    @sld = create(:doc_type, discipline: @discipline, code: "SLD", storage_type: "data_snapshot")
    @sch = create(:doc_type, discipline: @discipline, code: "SCH", storage_type: "file")
    @pid = create(:doc_type, discipline: @mechanical, code: "PID")
    create(:doc_type, discipline: @other_discipline, code: "OTH")
    @data_controller = create(:user)
    @data_controller.grant(DocType.required_role, @discipline)
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  test "a discipline's data controller downloads its own doc types only" do
    sign_in_and_set_project(@data_controller, @project)
    get :export, params: { discipline_id: @discipline.id, format: :xlsx }
    assert_response :success
    assert_equal %w[SCH SLD], exported_first_column.sort
  end

  test "the project-wide export has every discipline's doc types, for a project admin" do
    sign_in_and_set_project(@project_admin, @project)
    get :export, params: { project_id: @project.id, format: :xlsx }
    assert_response :success
    assert_equal %w[PID SCH SLD], exported_first_column.sort
  end

  test "a row holds what the doc type import reads back" do
    sign_in_and_set_project(@data_controller, @project)
    get :export, params: { discipline_id: @discipline.id, format: :xlsx }
    headings, *rows = exported_sheets.values.first
    sld = headings.zip(rows.find { |row| row.first == "SLD" }).to_h
    assert_equal DocType.enum_label(:storage_type, "data_snapshot"), sld[DocType.human_attribute_name(:storage_type)]
    assert_equal @sld.compliance_strategy.code, sld[DocType.human_attribute_name(:compliance_strategy)]
  end

  test "group_by storage type gives a sheet per storage type" do
    sign_in_and_set_project(@data_controller, @project)
    get :export, params: { discipline_id: @discipline.id, group_by: "storage_type", format: :xlsx }
    expected = %w[data_snapshot file].map { |key| DocType.enum_label(:storage_type, key) }
    assert_equal expected.sort, exported_sheets.keys.first(2).sort
  end

  test "a data controller of one discipline can't export the project-wide list" do
    sign_in_and_set_project(@data_controller, @project)
    get :export, params: { project_id: @project.id, format: :xlsx }
    assert_forbidden
  end

  test "a team member without the data controller role can't export" do
    sign_in_and_set_project(@team_member, @project)
    get :export, params: { discipline_id: @discipline.id, format: :xlsx }
    assert_forbidden
  end
end
