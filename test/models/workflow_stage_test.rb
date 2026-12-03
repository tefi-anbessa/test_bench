require "test_helper"

class WorkflowStageTest < ActiveSupport::TestCase
  def setup
    @workflow = create(:workflow)
  end

  test "exactly one initial stage is allowed per workflow" do
    create(:workflow_stage, workflow: @workflow, initial: true)
    second = build(:workflow_stage, workflow: @workflow, initial: true)
    refute second.valid?
    assert_includes second.errors[:initial], I18n.t("errors.messages.taken")
  end

  test "a workflow can have any number of non-initial stages alongside its one initial stage" do
    create(:workflow_stage, workflow: @workflow, initial: true)
    second = build(:workflow_stage, workflow: @workflow, initial: false)
    assert second.valid?
  end

  test "a different workflow can have its own, separate initial stage" do
    create(:workflow_stage, workflow: @workflow, initial: true)
    other_workflow = create(:workflow)
    other_initial = build(:workflow_stage, workflow: other_workflow, initial: true)
    assert other_initial.valid?
  end
end
