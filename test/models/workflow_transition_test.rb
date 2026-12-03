require "test_helper"

class WorkflowTransitionTest < ActiveSupport::TestCase
  def setup
    @workflow = create(:workflow)
    @from_stage = create(:workflow_stage, workflow: @workflow)
    @to_stage = create(:workflow_stage, workflow: @workflow)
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

  test "required_role must be a valid discipline role" do
    transition = build(:workflow_transition, from_stage: @from_stage, to_stage: @to_stage, required_role: "not_a_role")
    refute transition.valid?
    assert_includes transition.errors[:required_role], I18n.t("errors.messages.inclusion")
  end

  test "required_role accepts any standard discipline role" do
    transition = build(:workflow_transition, from_stage: @from_stage, to_stage: @to_stage, required_role: "checker")
    assert transition.valid?
  end
end
