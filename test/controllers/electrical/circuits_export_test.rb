# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
require "helpers/export_test_helper"

module Electrical
  # Spreadsheet export of the circuits index, for one switchboard or the
  # whole project - see app/controllers/concerns/exportable_resource.rb.
  class CircuitsExportTest < ActionController::TestCase
    tests CircuitsController
    include Devise::Test::ControllerHelpers
    include TestSetupHelpers
    include ExportTestHelper

    setup do
      setup_projects_and_users
      setup_disciplines(name: "Electrical")
      @board_a = create(:electrical_switchboard, discipline: @discipline)
      @board_b = create(:electrical_switchboard, discipline: @discipline)
      create(:electrical_circuit, switchboard: @board_a, serial: 1, phase: "L1")
      create(:electrical_circuit, switchboard: @board_a, serial: 2, phase: "L2")
      create(:electrical_circuit, switchboard: @board_b, serial: 1, phase: "L1")
      create(:electrical_circuit, switchboard: create(:electrical_switchboard, discipline: @other_discipline), serial: 1)
      @request.env["devise.mapping"] = Devise.mappings[:user]
    end

    test "the project-wide export has every switchboard's circuits, and no other project's" do
      sign_in_and_set_project(@team_member, @project)
      get :export, params: { discipline_id: @discipline.id, format: :xlsx }
      assert_response :success
      assert_equal [@board_a.label, @board_a.label, @board_b.label].sort, exported_first_column.sort
    end

    test "group_by switchboard gives a sheet per switchboard, headed as the switchboard" do
      sign_in_and_set_project(@team_member, @project)
      get :export, params: { discipline_id: @discipline.id, group_by: "tag", format: :xlsx }
      sheets = exported_sheets
      assert_equal 3, sheets.size
      assert_equal Electrical::Switchboard.model_name.human, sheets.values.first.first.first
      assert_equal Electrical::Switchboard.model_name.human, exported_summary[I18n.t("exports.summary.grouped_by")]
    end

    test "a switchboard's export has only its circuits, and records the switchboard" do
      sign_in_and_set_project(@team_member, @project)
      get :export, params: { switchboard_id: @board_a.id, group_by: "phase", format: :xlsx }
      assert_response :success
      expected = %w[L1 L2].map { |key| Electrical::Circuit.enum_label(:phase, key) }.sort
      assert_equal expected, exported_sheets.keys.first(2)
      assert_equal @board_a.label, exported_summary[Electrical::Switchboard.model_name.human]
      assert_includes exported_filename, @board_a.label.gsub(/[^\p{L}\p{M}\p{N}-]+/, "_")
    end

    test "a user with no role in the project can't export" do
      sign_in_and_set_project(@regular_user, @project)
      get :export, params: { switchboard_id: @board_a.id, format: :xlsx }
      assert_response :conflict
    end
  end
end
