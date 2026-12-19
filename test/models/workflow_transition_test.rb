require "test_helper"

class WorkflowTransitionTest < ActiveSupport::TestCase
  def setup
    @workflow = create(:workflow)
    @from_stage = create(:workflow_stage, workflow: @workflow)
    @to_stage = create(:workflow_stage, workflow: @workflow)
  end

  test "ransackable_attributes search actually filters results" do
    transition = create(:workflow_transition, from_stage: @from_stage, to_stage: @to_stage, name: "Ransack Search Probe")
    other = create(:workflow_transition)

    result = Workflows::Transition.ransack(name_eq: "Ransack Search Probe").result

    assert_includes result, transition
    refute_includes result, other
  end

  test "ransackable_associations search through from_stage actually filters results" do
    @from_stage.update!(name: "Ransack Search Probe")
    transition = create(:workflow_transition, from_stage: @from_stage, to_stage: @to_stage)
    other = create(:workflow_transition)

    result = Workflows::Transition.ransack(from_stage_name_eq: "Ransack Search Probe").result

    assert_includes result, transition
    refute_includes result, other
  end

  test "from_stage and to_stage must belong to the same workflow" do
    stage_on_another_workflow = create(:workflow_stage)
    transition = build(:workflow_transition, from_stage: @from_stage, to_stage: stage_on_another_workflow)
    refute transition.valid?
    assert_includes transition.errors[:to_stage], I18n.t("errors.messages.invalid")
  end

  test "valid when both stages belong to the same workflow" do
    transition = build(:workflow_transition, from_stage: @from_stage, to_stage: @to_stage)
    assert transition.valid?
  end

  test "display_name translates a transition of a global workflow whose code has a translation" do
    transition = create(:workflow_transition, from_stage: @from_stage, to_stage: @to_stage, code: "approve")
    assert_equal I18n.t("workflow.transition.name.approve"), transition.display_name
  end

  test "display_name falls back to the stored name for a global transition with no matching translation" do
    transition = create(:workflow_transition, from_stage: @from_stage, to_stage: @to_stage)
    assert_equal transition.name, transition.display_name
  end

  test "display_name doesn't raise for a brand new transition with no from_stage set" do
    transition = Workflows::Transition.new
    assert_nil transition.display_name
  end

  test "display_name always returns the stored name for a transition of a project-owned workflow" do
    project = create(:project)
    project_workflow = create(:workflow, project: project, variant_reason: "Needs a bespoke review path")
    from_stage = create(:workflow_stage, workflow: project_workflow)
    to_stage = create(:workflow_stage, workflow: project_workflow)
    transition = create(:workflow_transition, from_stage: from_stage, to_stage: to_stage, code: "approve")
    assert_equal transition.name, transition.display_name
  end
end
