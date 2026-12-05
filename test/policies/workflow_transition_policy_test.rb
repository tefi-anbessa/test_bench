# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"

class WorkflowTransitionPolicyTest < ActiveSupport::TestCase
  include TestSetupHelpers

  setup do
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
    setup_accredited_users(:designer)
    @checker = create(:user)
    @checker.grant(:checker, @discipline)

    @workflow = create(:workflow)
    @draft = create(:workflow_stage, workflow: @workflow, initial: true, required_role: "designer")
    @checking = create(:workflow_stage, workflow: @workflow, required_role: "checker")
    @approved = create(:workflow_stage, workflow: @workflow)
    @submit = create(:workflow_transition, from_stage: @draft, to_stage: @checking)
    @approve = create(:workflow_transition, from_stage: @checking, to_stage: @approved)

    @document = create(:document, discipline: @discipline)
    step = create(:compliance_strategy_step, workflow: @workflow)
    @issue = create(:issue, document: @document, compliance_strategy_step: step, current_stage: @draft)
  end

  def policy(user, transition)
    user_context = ApplicationPolicy::UserContext.new(user, @project)
    Workflows::TransitionPolicy.new(user_context, [@issue, transition])
  end

  test "a stage with its own discipline pin checks that discipline's role-holders, not the issuable's own" do
    instrumentation = create(:discipline, project: @project)
    instrumentation_checker = create(:user)
    instrumentation_checker.grant(:checker, instrumentation)
    pinned = create(:workflow_stage, workflow: @workflow, required_role: "checker", discipline: instrumentation)
    cross_discipline = create(:workflow_transition, from_stage: pinned, to_stage: @approved)
    @issue.update_columns(current_stage_id: pinned.id)

    assert policy(instrumentation_checker, cross_discipline).perform?
    # @checker is accredited checker on @discipline (Electrical, the
    # issue's own) - not on the pinned stage's discipline.
    refute policy(@checker, cross_discipline).perform?
  end

  test "an accredited designer can fire a designer-required transition from the issue's current stage" do
    assert policy(@accredited_user, @submit).perform?
  end

  test "a user without the required role cannot fire the transition" do
    refute policy(@checker, @submit).perform?
  end

  test "an admin can always fire the transition" do
    assert policy(@admin, @submit).perform?
  end

  test "even an accredited checker cannot fire a transition that isn't available from the issue's current stage" do
    refute policy(@checker, @approve).perform?
  end

  test "a checker can fire the approve transition once the issue has actually reached that stage" do
    @issue.update_columns(current_stage_id: @checking.id)
    assert policy(@checker, @approve).perform?
  end

  test "a user with no role at all cannot fire any transition" do
    refute policy(@regular_user, @submit).perform?
  end

  test "no user (unauthenticated) cannot fire any transition" do
    refute policy(nil, @submit).perform?
  end
end
