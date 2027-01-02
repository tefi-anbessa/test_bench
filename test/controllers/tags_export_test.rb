# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
require "helpers/export_test_helper"

# Spreadsheet export of the tags index, for one discipline or the whole
# project - see app/controllers/concerns/exportable_resource.rb.
class TagsExportTest < ActionController::TestCase
  tests TagsController
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers
  include ExportTestHelper

  setup do
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
    @mechanical = @project.disciplines.find_by!(name: "Mechanical")
    @pump_room = create(:location, project: @project, name: "Pump Room")
    @board = create(:tag, discipline: @discipline, prefix: "SB", serial: 1, stage: 2, location: @pump_room)
    @heater = create(:tag, discipline: @discipline, prefix: "EH", serial: 1, stage: 1, location: nil, parent: @board)
    @pump = create(:tag, discipline: @mechanical, prefix: "P", serial: 1, stage: 1, location: nil)
    create(:tag, discipline: @other_discipline, prefix: "SB", serial: 9)
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  test "a discipline's export has its own tags only" do
    sign_in_and_set_project(@team_member, @project)
    get :export, params: { discipline_id: @discipline.id, format: :xlsx }
    assert_response :success
    assert_equal [@heater.label, @board.label].sort, exported_first_column.sort
    assert_includes exported_filename, @discipline.code
  end

  test "the project-wide export has every discipline's tags, and no other project's" do
    sign_in_and_set_project(@team_member, @project)
    get :export, params: { project_id: @project.id, format: :xlsx }
    assert_response :success
    assert_equal [@heater.label, @board.label, @pump.label].sort, exported_first_column.sort
  end

  test "a row holds what the tag import reads back" do
    sign_in_and_set_project(@team_member, @project)
    get :export, params: { discipline_id: @discipline.id, format: :xlsx }
    headings, *rows = exported_sheets.values.first
    heater = headings.zip(rows.find { |row| row.first == @heater.label }).to_h
    assert_equal @discipline.code, heater[Tag.human_attribute_name(:discipline)]
    assert_equal @project.chain_label(@discipline.code, @board.label), heater[Tag.human_attribute_name(:parent)]
    board = headings.zip(rows.find { |row| row.first == @board.label }).to_h
    assert_equal "Pump Room", board[Tag.human_attribute_name(:location)]
  end

  test "group_by stage gives a sheet per stage, in numeric order" do
    sign_in_and_set_project(@team_member, @project)
    get :export, params: { project_id: @project.id, group_by: "stage", format: :xlsx }
    assert_equal ["1", "2", I18n.t("exports.summary.sheet")], exported_sheets.keys
  end

  test "group_by discipline gives a sheet per discipline" do
    sign_in_and_set_project(@team_member, @project)
    get :export, params: { project_id: @project.id, group_by: "discipline", format: :xlsx }
    assert_equal [@discipline.code, @mechanical.code, I18n.t("exports.summary.sheet")].sort, exported_sheets.keys.sort
  end

  test "group_by parent gives a sheet per parent, then one for tags without a parent" do
    sign_in_and_set_project(@team_member, @project)
    get :export, params: { discipline_id: @discipline.id, group_by: "parent", format: :xlsx }
    parent_sheet = @project.chain_label(@discipline.code, @board.label)
    assert_equal [parent_sheet, I18n.t("exports.no_value"), I18n.t("exports.summary.sheet")], exported_sheets.keys
    assert_equal [@heater.label], exported_first_column
  end

  test "the index's search filters the export" do
    sign_in_and_set_project(@team_member, @project)
    get :export, params: { discipline_id: @discipline.id, q: { prefix_cont: "EH" }, format: :xlsx }
    assert_equal [@heater.label], exported_first_column
    assert_includes exported_filename, I18n.t("exports.filename.filtered")
  end

  test "a user with no role in the project can't export" do
    sign_in_and_set_project(@regular_user, @project)
    get :export, params: { discipline_id: @discipline.id, format: :xlsx }
    assert_response :conflict
  end
end
