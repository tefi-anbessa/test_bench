# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"

module Electrical
  # Spreadsheet export through TagablesController - see
  # app/controllers/concerns/exportable_resource.rb and TagablesController's
  # export_model_class/export_records/authorize_export! hooks. Motors stand
  # in for every tagable type, which all share those hooks.
  class MotorsExportTest < ActionController::TestCase
    tests TagablesController
    include Devise::Test::ControllerHelpers
    include TestSetupHelpers

    setup do
      setup_projects_and_users
      setup_disciplines(name: "Electrical")
      @induction = motor(@discipline, :induction)
      @dc = motor(@discipline, :dc)
      @elsewhere = motor(@other_discipline, :induction, prefix: "OTH")
      @request.env["devise.mapping"] = Devise.mappings[:user]
    end

    def motor(discipline, motor_type, prefix: "MTR")
      tag = create(:tag, :unique_tag, discipline: discipline, prefix: prefix, suffix: "", tagable_type: "Electrical::Motor")
      create(:electrical_motor, tag: tag, motor_type: motor_type)
    end

    def export(q: nil)
      get :export, params: { discipline_id: @discipline.id, tagable_type: "Electrical::Motor", q: q, format: :xlsx }.compact
    end

    # The download's sheets as { name => rows }, read back with roo.
    def sheets
      file = Tempfile.new(["export", ".xlsx"], binmode: true)
      file.write(response.body)
      file.flush
      workbook = Roo::Excelx.new(file.path)
      workbook.sheets.to_h { |name| [name, workbook.sheet(name).to_a] }
    ensure
      file&.close!
    end

    def filename
      response.headers["Content-Disposition"][/filename="([^"]+)"/, 1]
    end

    def exported_tags
      sheets.values.first.drop(1).map(&:first)
    end

    test "a team member downloads the discipline's motors, and no other discipline's" do
      sign_in_and_set_project(@team_member, @project)
      export
      assert_response :success
      assert_equal Mime[:xlsx].to_s, response.media_type
      assert_equal [@induction.tag.label, @dc.tag.label].sort, exported_tags.sort
      refute_includes exported_tags, @elsewhere.tag.label
    end

    test "the file is named by project, discipline, model and date" do
      sign_in_and_set_project(@team_member, @project)
      export
      assert_includes filename, @project.code
      assert_includes filename, @discipline.code
      assert filename.end_with?("#{Date.current.iso8601}.xlsx"), filename
      refute_includes filename, I18n.t("exports.filename.filtered")
    end

    test "the index's search filters the export, and the summary and file name record it" do
      sign_in_and_set_project(@team_member, @project)
      export(q: { motor_type_eq: Electrical::Motor.motor_types["dc"] })
      assert_equal [@dc.tag.label], exported_tags

      summary = sheets.values.last.to_h
      assert_includes summary[I18n.t("exports.summary.filter")], Electrical::Motor.enum_label(:motor_type, "dc")
      assert_equal 1, summary[I18n.t("exports.summary.records")]
      assert_includes filename, I18n.t("exports.filename.filtered")
    end

    test "an unfiltered export says so on its summary sheet" do
      sign_in_and_set_project(@team_member, @project)
      export
      summary = sheets.values.last.to_h
      assert_equal I18n.t("exports.summary.no_filter"), summary[I18n.t("exports.summary.filter")]
      assert_equal @team_member.label, summary[I18n.t("exports.summary.exported_by")]
    end

    test "a user with no role in the project can't export, and sees the conflict page" do
      sign_in_and_set_project(@regular_user, @project)
      export
      assert_response :conflict
      assert_equal "text/html", response.media_type
    end

    test "group_by gives a sheet per value, recorded on the summary sheet and in the file name" do
      sign_in_and_set_project(@team_member, @project)
      get :export, params: { discipline_id: @discipline.id, tagable_type: "Electrical::Motor", group_by: "motor_type", format: :xlsx }
      assert_response :success

      expected = %w[dc induction].map { |key| Electrical::Motor.enum_label(:motor_type, key) }.sort
      assert_equal expected, sheets.keys.first(2)
      column = Electrical::Motor.human_attribute_name(:motor_type)
      assert_equal column, sheets.values.last.to_h[I18n.t("exports.summary.grouped_by")]
      assert_includes filename, I18n.t("exports.filename.grouped_by", column: column).tr(" ", "_")
    end

    test "a group_by the model doesn't offer is a conflict" do
      sign_in_and_set_project(@team_member, @project)
      get :export, params: { discipline_id: @discipline.id, tagable_type: "Electrical::Motor", group_by: "notes", format: :xlsx }
      assert_response :conflict
    end

    test "an unauthenticated request is sent to sign in" do
      export
      assert_response :unauthorized
    end
  end
end
