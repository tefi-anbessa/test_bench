# frozen_string_literal: true
require "application_system_test_case"
require "helpers/system_test_helpers"

class WorkflowsSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers
  include Warden::Test::Helpers
  include SystemTestHelpers

  setup do
    setup_projects_and_users
    @workflow = create(:workflow, name: "Simple Review", code: "simple_review")
    @draft = create(:workflow_stage, workflow: @workflow, name: "Draft", position: 1, initial: true, required_role: "designer")
    @checking = create(:workflow_stage, workflow: @workflow, name: "Checking", position: 2, required_role: "checker")
    @transition = create(:workflow_transition, name: "Submit for Checking",
      from_stage: @draft, to_stage: @checking)
  end

  test "admin can view the index and see a New Workflow button" do
    sign_in @admin
    visit workflows_path
    assert_text I18n.t("workflows.index.header")
    assert_link I18n.t("actions.new"), href: new_workflow_path
    assert_link @workflow.label, href: workflow_path(@workflow)
  end

  test "admin can view a workflow's show page, including its stages and transitions" do
    sign_in @admin
    visit workflow_path(@workflow)
    assert_text I18n.t("workflows.show.header", label: @workflow.label)

    assert_text @draft.display_name
    assert_text @checking.display_name
    assert_text "designer"
    assert_text "checker"

    assert_text @transition.display_name
    assert_link I18n.t("actions.new"), href: new_workflow_stage_path(@workflow)
    assert_link I18n.t("actions.new"), href: new_workflow_transition_path(@workflow)
  end

  test "admin can add a new stage to a workflow" do
    sign_in @admin
    visit workflow_path(@workflow)
    click_link I18n.t("actions.new"), href: new_workflow_stage_path(@workflow)
    assert_text I18n.t("workflows.stages.new.header", workflow: @workflow.label)

    fill_in I18n.t("activerecord.attributes.workflows/stage.name"), with: "Approved"
    fill_in I18n.t("activerecord.attributes.workflows/stage.position"), with: "3"
    select "Checker", from: I18n.t("activerecord.attributes.workflows/stage.required_role")

    assert_difference("Workflows::Stage.count", 1) do
      click_button I18n.t("actions.create")
      sleep 1.0 # Give database time to commit
    end
    assert_current_path workflow_path(@workflow)
    assert_text "Approved"
  end

  test "admin can add a new transition to a workflow" do
    sign_in @admin
    approved = create(:workflow_stage, workflow: @workflow, name: "Approved", position: 3)
    visit workflow_path(@workflow)
    click_link I18n.t("actions.new"), href: new_workflow_transition_path(@workflow)
    assert_text I18n.t("workflows.transitions.new.header", workflow: @workflow.label)

    fill_in I18n.t("activerecord.attributes.workflows/transition.name"), with: "Approve"
    select @checking.label, from: I18n.t("activerecord.attributes.workflows/transition.from_stage_id")
    select approved.label, from: I18n.t("activerecord.attributes.workflows/transition.to_stage_id")

    assert_difference("Workflows::Transition.count", 1) do
      click_button I18n.t("actions.create")
      sleep 1.0 # Give database time to commit
    end
    assert_current_path workflow_path(@workflow)
    assert_text "Approve"
  end

  test "a team member can view a workflow but cannot edit its graph" do
    sign_in @team_member
    visit workflow_path(@workflow)
    assert_text I18n.t("workflows.show.header", label: @workflow.label)
    assert_no_link href: new_workflow_stage_path(@workflow)
    assert_no_link href: new_workflow_transition_path(@workflow)
    assert_no_link href: edit_workflow_path(@workflow)
  end

  test "a project_admin can clone a global workflow into their own project" do
    sign_in @project_admin
    visit workflow_path(@workflow)
    assert_text I18n.t("workflows.clone_to_project.header")

    select @project.long_label, from: I18n.t("activerecord.attributes.workflow.project_id")
    fill_in I18n.t("activerecord.attributes.workflow.variant_reason"), with: "Needs a bespoke review path"
    click_button I18n.t("workflows.clone_to_project.submit")

    # assert_text waits for the redirect to actually land before the DB
    # query below runs - a raw AR query has no built-in wait, so checking
    # it first would race the server's still-in-flight request.
    assert_text I18n.t("workflows.clone_to_project.notice", project: @project.label)
    clone = Workflow.where(project: @project).order(:created_at).last
    assert_not_nil clone
    assert_current_path workflow_path(clone)
  end
end
