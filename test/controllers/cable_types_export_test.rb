# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
require "helpers/export_test_helper"

# Spreadsheet export of the cable types index, for one discipline or the
# whole project - see app/controllers/concerns/exportable_resource.rb.
class CableTypesExportTest < ActionController::TestCase
  tests CableTypesController
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers
  include ExportTestHelper

  setup do
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
    @instrument = @project.disciplines.find_by!(name: "Instrument")
    @power = create(:electrical_cable_type, discipline: @discipline, primary_role: :power_distribution, construction: "core")
    @control = create(:electrical_cable_type, discipline: @discipline, primary_role: :electrical_control, construction: "core")
    @signal = create(:instrument_cable_type, discipline: @instrument)
    create(:electrical_cable_type, discipline: @other_discipline)
    @custodian = create(:user)
    @custodian.grant(CableType.required_role, @discipline)
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  test "a discipline's custodian downloads its own cable types only" do
    sign_in_and_set_project(@custodian, @project)
    get :export, params: { discipline_id: @discipline.id, format: :xlsx }
    assert_response :success
    assert_equal [@power.code, @control.code].sort, exported_first_column.sort
  end

  test "the project-wide export has every discipline's cable types, for a project admin" do
    sign_in_and_set_project(@project_admin, @project)
    get :export, params: { project_id: @project.id, format: :xlsx }
    assert_response :success
    assert_equal [@power.code, @control.code, @signal.code].sort, exported_first_column.sort
  end

  test "enum columns are written as their labels, under the import's headings" do
    sign_in_and_set_project(@custodian, @project)
    get :export, params: { discipline_id: @discipline.id, format: :xlsx }
    headings, *rows = exported_sheets.values.first
    power = headings.zip(rows.find { |row| row.first == @power.code }).to_h
    assert_equal CableType.enum_label(:primary_role, "power_distribution"), power[CableType.human_attribute_name(:primary_role)]
    assert_equal 2.5, power[CableType.human_attribute_name(:csa)]
  end

  test "jsonb columns are written as the JSON text their import reads" do
    @power.update!(environment_protection: { "water penetration" => "protected" })
    sign_in_and_set_project(@custodian, @project)
    get :export, params: { discipline_id: @discipline.id, format: :xlsx }
    headings, *rows = exported_sheets.values.first
    power = headings.zip(rows.find { |row| row.first == @power.code }).to_h
    assert_equal '{"water penetration":"protected"}', power[CableType.human_attribute_name(:environment_protection)]
  end

  test "group_by primary role gives a sheet per role" do
    sign_in_and_set_project(@custodian, @project)
    get :export, params: { discipline_id: @discipline.id, group_by: "primary_role", format: :xlsx }
    expected = [CableType.enum_label(:primary_role, "electrical_control"), CableType.enum_label(:primary_role, "power_distribution")]
    assert_equal expected.sort, exported_sheets.keys.first(2).sort
  end

  test "a custodian of one discipline can't export the project-wide list" do
    sign_in_and_set_project(@custodian, @project)
    get :export, params: { project_id: @project.id, format: :xlsx }
    assert_forbidden
  end

  test "a team member without the custodian role can't export" do
    sign_in_and_set_project(@team_member, @project)
    get :export, params: { discipline_id: @discipline.id, format: :xlsx }
    assert_forbidden
  end
end
