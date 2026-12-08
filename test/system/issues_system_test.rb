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
