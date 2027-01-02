# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
require "helpers/export_test_helper"

module Electrical
  # Spreadsheet export of the demands index - see
  # app/controllers/concerns/exportable_resource.rb.
  class DemandsExportTest < ActionController::TestCase
    tests DemandsController
    include Devise::Test::ControllerHelpers
    include TestSetupHelpers
    include ExportTestHelper

    setup do
      setup_projects_and_users
      setup_disciplines(name: "Electrical")
      @power = create(:electrical_demand, :power_pf_basis, demandable: create(:electrical_light_cct, discipline: @discipline))
      @current = create(:electrical_demand, :current_pf_basis, demandable: create(:electrical_light_cct, discipline: @discipline))
      @elsewhere = create(:electrical_demand, demandable: create(:electrical_light_cct, discipline: @other_discipline))
      @request.env["devise.mapping"] = Devise.mappings[:user]
    end

    def export(**params)
      get :export, params: { discipline_id: @discipline.id, format: :xlsx, **params }
    end

    test "a team member downloads the project's demands, and no other project's" do
      sign_in_and_set_project(@team_member, @project)
      export
      assert_response :success
      assert_equal [@power.label, @current.label].sort, exported_first_column.sort
    end

    test "the index's search filters the export" do
      sign_in_and_set_project(@team_member, @project)
      export(q: { basis_eq: Electrical::Demand.bases["current_pf"] })
      assert_equal [@current.label], exported_first_column
    end

    test "group_by basis gives a sheet per basis, named by its key, with the label in its cells" do
      sign_in_and_set_project(@team_member, @project)
      export(group_by: "basis")
      sheets = exported_sheets
      assert_equal %w[current_pf power_pf], sheets.keys.first(2)
      basis = sheets["power_pf"].first.index(Electrical::Demand.human_attribute_name(:basis))
      assert_equal Electrical::Demand.enum_label(:basis, "power_pf"), sheets["power_pf"].second[basis]
    end

    test "a group_by the model doesn't offer is a conflict" do
      sign_in_and_set_project(@team_member, @project)
      export(group_by: "supply")
      assert_conflict(I18n.t("errors.conflict.invalid_param"))
    end

    test "a user with no role in the project can't export" do
      sign_in_and_set_project(@regular_user, @project)
      export
      assert_response :conflict
    end
  end
end
