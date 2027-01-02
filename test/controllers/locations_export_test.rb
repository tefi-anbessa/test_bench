# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
require "helpers/export_test_helper"

# Spreadsheet export of a project's locations - see
# app/controllers/concerns/exportable_resource.rb.
class LocationsExportTest < ActionController::TestCase
  tests LocationsController
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers
  include ExportTestHelper

  setup do
    setup_projects_and_users
    @site = create(:location, project: @project, name: "Site")
    @annex = create(:location, project: @project, name: "Annex")
    @pump_room = create(:location, project: @project, name: "Pump Room", parent: @site)
    @store = create(:location, project: @project, name: "Store", parent: @annex)
    @elsewhere = create(:location, project: @other_project, name: "Elsewhere")
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  def export(**params)
    get :export, params: { project_id: @project.id, format: :xlsx, **params }
  end

  test "a team member downloads the project's locations, and no other project's" do
    sign_in_and_set_project(@team_member, @project)
    export
    assert_response :success
    assert_equal %w[Annex Pump\ Room Site Store], exported_first_column.sort
  end

  test "the index's search filters the export" do
    sign_in_and_set_project(@team_member, @project)
    export(q: { name_cont: "Room" })
    assert_equal ["Pump Room"], exported_first_column
    assert_includes exported_filename, I18n.t("exports.filename.filtered")
  end

  test "group_by parent gives a sheet per parent, then one for top-level locations" do
    sign_in_and_set_project(@team_member, @project)
    export(group_by: "parent")
    assert_equal ["Annex", "Site", I18n.t("exports.no_value"), I18n.t("exports.summary.sheet")], exported_sheets.keys
    assert_equal ["Store"], exported_first_column
  end

  test "a group_by the model doesn't offer is a conflict" do
    sign_in_and_set_project(@team_member, @project)
    export(group_by: "exposure")
    assert_conflict(I18n.t("errors.conflict.invalid_param"))
  end

  test "a user with no role in the project can't export" do
    sign_in_and_set_project(@regular_user, @project)
    export
    assert_response :conflict
  end
end
