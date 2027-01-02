# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"

# Shared setup for the two exports of a :data_snapshot document's content
# (see app/controllers/concerns/document_content_export.rb): a document
# whose content model is Electrical::Motor, with one motor.
module DocumentContentExportTestSetup
  extend ActiveSupport::Concern
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers

  included do
    setup do
      setup_projects_and_users
      setup_disciplines(name: "Electrical")
      @dt = create(:doc_type, discipline: @discipline)
      @document = create(:document, doc_type: @dt,
        data_snapshot_source: build(:data_snapshot_source, content_model: "Electrical::Motor", document: nil))
      @motor = motor(:induction)
      @request.env["devise.mapping"] = Devise.mappings[:user]
    end
  end

  def motor(motor_type)
    tag = create(:tag, :unique_tag, discipline: @discipline, prefix: "MTR", suffix: "", tagable_type: "Electrical::Motor")
    create(:electrical_motor, tag: tag, motor_type: motor_type)
  end

  # The download's sheets as { name => rows }, read back with roo.
  def sheets
    file = Tempfile.new(["export", ".xlsx"], binmode: true)
    file.write(response.body)
    file.flush
    workbook = Roo::Excelx.new(file.path)
    workbook.sheets.to_h { |name| [name, workbook.sheet(name).first_row ? workbook.sheet(name).to_a : []] }
  ensure
    file&.close!
  end

  def filename
    response.headers["Content-Disposition"][/filename="([^"]+)"/, 1]
  end

  def exported_tags
    sheets.values.first.drop(1).map(&:first)
  end

  def summary
    sheets.values.last.to_h
  end
end

class DocumentExportTest < ActionController::TestCase
  tests DocumentsController
  include DocumentContentExportTestSetup

  test "a team member downloads the document's current content, with the document on the summary sheet" do
    sign_in_and_set_project(@team_member, @project)
    get :export_content, params: { id: @document.id, format: :xlsx }

    assert_response :success
    assert_equal Mime[:xlsx].to_s, response.media_type
    assert_equal [@motor.tag.label], exported_tags
    assert_equal @document.doc_number, summary[Document.model_name.human]
    assert_equal I18n.t("exports.summary.content_current"), summary[I18n.t("exports.summary.content")]
    assert filename.end_with?("#{Date.current.iso8601}.xlsx"), filename
  end

  test "group_by uses the content model's keys" do
    motor(:dc)
    sign_in_and_set_project(@team_member, @project)
    get :export_content, params: { id: @document.id, group_by: "motor_type", format: :xlsx }

    expected = %w[dc induction].map { |key| Electrical::Motor.enum_label(:motor_type, key) }.sort
    assert_equal expected, sheets.keys.first(2)
  end

  test "a group_by the content model doesn't offer is a conflict" do
    sign_in_and_set_project(@team_member, @project)
    get :export_content, params: { id: @document.id, group_by: "notes", format: :xlsx }
    assert_response :conflict
  end

  test "a file-storage document has no content to export" do
    file_document = create(:document, doc_type: create(:doc_type, discipline: @discipline, storage_type: :file))
    sign_in_and_set_project(@team_member, @project)
    get :export_content, params: { id: file_document.id, format: :xlsx }
    assert_conflict(I18n.t("errors.conflict.invalid_type"))
  end

  test "a user with no role in the project can't export" do
    sign_in_and_set_project(@regular_user, @project)
    get :export_content, params: { id: @document.id, format: :xlsx }
    assert_response :conflict
  end
end

class IssueSnapshotExportTest < ActionController::TestCase
  tests IssuesController
  include DocumentContentExportTestSetup

  setup do
    @issue = create(:issue, document: @document)
    transition = create(:workflow_transition, from_stage: @issue.current_stage,
      to_stage: create(:workflow_stage, workflow: @issue.current_stage.workflow))
    @event = create(:workflow_transition_event, issuable: @issue, transition: transition)
    DataSnapshot.capture_for!(@event)
  end

  def export(**params)
    get :export_snapshot, params: { id: @issue.id, event_id: @event.id, format: :xlsx, **params }
  end

  test "the export is the content as of the transition, not the current data" do
    @motor.update!(notes: "Changed after issue")
    motor(:dc)
    sign_in_and_set_project(@team_member, @project)
    export

    assert_response :success
    assert_equal [@motor.tag.label], exported_tags
    notes = sheets.values.first.first.index(Electrical::Motor.human_attribute_name(:notes))
    refute_equal "Changed after issue", sheets.values.first.second[notes]
  end

  test "the summary and file name say which issue and transition the content is from" do
    sign_in_and_set_project(@team_member, @project)
    export

    assert_equal @issue.revision_code, summary[Issue.model_name.human]
    as_of = I18n.t("exports.summary.content_as_of", transition: @event.transition.display_name,
      date: I18n.l(@event.created_at, format: :long))
    assert_equal as_of, summary[I18n.t("exports.summary.content")]
    assert_includes filename, @issue.revision_code
    assert filename.end_with?("#{@event.created_at.to_date.iso8601}.xlsx"), filename
  end

  test "group_by gives a sheet per value" do
    sign_in_and_set_project(@team_member, @project)
    export(group_by: "motor_type")
    assert_equal Electrical::Motor.enum_label(:motor_type, "induction"), sheets.keys.first
  end

  test "a user with no role in the project can't export" do
    sign_in_and_set_project(@regular_user, @project)
    export
    assert_response :conflict
  end
end
