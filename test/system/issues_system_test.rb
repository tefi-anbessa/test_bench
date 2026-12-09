# frozen_string_literal: true
require "application_system_test_case"
require "helpers/system_test_helpers"

class IssuesSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers
  include Warden::Test::Helpers
  include SystemTestHelpers

  setup do
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
    setup_accredited_users(:designer)
    @dt = create(:doc_type, discipline: @discipline)
    @document = create(:document, doc_type: @dt)
    @milestone = create(:compliance_strategy_step, compliance_strategy: @dt.compliance_strategy)
  end

  test "an accredited user creates an issue from the Document show page's own header, not a buried button" do
    sign_in @accredited_user
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit document_path(@document)

    # The New Issue action lives in the header action bar, not inside the
    # collapsible revision-history card - it must be visible without
    # expanding that card first.
    assert_no_selector "#issues.show"
    assert_link I18n.t("actions.new"), href: new_document_issue_path(@document)

    click_link I18n.t("actions.new"), href: new_document_issue_path(@document)
    assert_text I18n.t("issues.new.header", document: @document.long_label)

    fill_in I18n.t("activerecord.attributes.issue.revision_code"), with: "A"
    fill_in I18n.t("activerecord.attributes.issue.reason"), with: "Issued for Design"
    select @milestone.label, from: I18n.t("activerecord.attributes.issue.compliance_strategy_step_id")

    assert_difference("Issue.count", 1) do
      click_button I18n.t("actions.create")
      sleep 1.0 # Give database time to commit
    end
    issue = Issue.order(:created_at).last
    assert_current_path issue_path(issue)
  end

  test "creating an issue for a file-storage doc type requires an uploaded file" do
    file_dt = create(:doc_type, discipline: @discipline, storage_type: :file)
    file_document = create(:document, doc_type: file_dt)
    file_milestone = create(:compliance_strategy_step, compliance_strategy: file_dt.compliance_strategy)

    sign_in @accredited_user
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit new_document_issue_path(file_document)

    fill_in I18n.t("activerecord.attributes.issue.revision_code"), with: "A"
    fill_in I18n.t("activerecord.attributes.issue.reason"), with: "Issued for Design"
    select file_milestone.label, from: I18n.t("activerecord.attributes.issue.compliance_strategy_step_id")

    assert_no_difference("Issue.count") do
      click_button I18n.t("actions.create")
      sleep 1.0 # Give database time to commit
    end

    # Re-fill the whole form rather than rely on the failed submission's
    # re-render having retained these fields' prior values.
    fill_in I18n.t("activerecord.attributes.issue.revision_code"), with: "A"
    fill_in I18n.t("activerecord.attributes.issue.reason"), with: "Issued for Design"
    select file_milestone.label, from: I18n.t("activerecord.attributes.issue.compliance_strategy_step_id")
    attach_file I18n.t("activerecord.attributes.issue.file"),
      Rails.root.join("app/assets/images/HAL9000.jpg")
    assert_difference("Issue.count", 1) do
      click_button I18n.t("actions.create")
      sleep 1.0 # Give database time to commit
    end
    assert Issue.order(:created_at).last.file.attached?
  end

  test "the revision-history table on the Document show page lists revision code, reason, and milestone" do
    issue = create(:issue, document: @document, compliance_strategy_step: @milestone,
      revision_code: "A", reason: "Issued for Design")
    sign_in @accredited_user
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit document_path(@document)

    find("#issues_header").click
    assert_text issue.revision_code
    assert_text issue.reason
    assert_text @milestone.label
  end

  test "firing a transition advances the issue's stage and records it in the transition history" do
    issue = create(:issue, document: @document, compliance_strategy_step: @milestone)
    next_stage = create(:workflow_stage, workflow: issue.current_stage.workflow)
    transition = create(:workflow_transition, name: "Submit for Checking",
      from_stage: issue.current_stage, to_stage: next_stage)

    sign_in @accredited_user
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit issue_path(issue)
    assert_text issue.current_stage.display_name

    click_button transition.display_name
    assert_text next_stage.display_name
    assert_text transition.display_name
  end

  test "firing a transition for a file-storage issue requires either a new upload or confirming the file is unchanged" do
    file_dt = create(:doc_type, discipline: @discipline, storage_type: :file)
    file_document = create(:document, doc_type: file_dt)
    file_milestone = create(:compliance_strategy_step, compliance_strategy: file_dt.compliance_strategy)
    file_issue = create(:issue, document: file_document, compliance_strategy_step: file_milestone,
      file: { io: File.open(Rails.root.join("app/assets/images/HAL9000.jpg")),
              filename: "HAL9000.jpg", content_type: "image/jpeg" })
    stage2 = create(:workflow_stage, workflow: file_issue.current_stage.workflow)
    stage3 = create(:workflow_stage, workflow: file_issue.current_stage.workflow)
    transition1 = create(:workflow_transition, name: "Submit for Checking",
      from_stage: file_issue.current_stage, to_stage: stage2)
    transition2 = create(:workflow_transition, name: "Approve", from_stage: stage2, to_stage: stage3)

    sign_in @accredited_user
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit issue_path(file_issue)

    # Firing with neither a new upload nor "unchanged" confirmed is rejected.
    click_button transition1.display_name
    assert_text I18n.t("flash.transition.alert_missing_file_decision", transition: transition1.name)
    assert_text file_issue.current_stage.display_name

    attach_file I18n.t("activerecord.attributes.issue.file"),
      Rails.root.join("app/assets/images/HAL9000.jpg")
    click_button transition1.display_name
    assert_text stage2.display_name
    find("#issue_transition_history_header").click
    assert_text I18n.t("show.download_file")

    check "file_unchanged"
    click_button transition2.display_name
    assert_text stage3.display_name
  end

  test "an issue becomes read-only once its workflow reaches a terminal stage" do
    issue = create(:issue, document: @document, compliance_strategy_step: @milestone)
    assert issue.current_stage.terminal?

    sign_in @accredited_user
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit issue_path(issue)
    assert_no_link href: edit_issue_path(issue)

    visit document_path(@document)
    find("#issues_header").click
    assert_no_link href: edit_issue_path(issue)
  end
end
