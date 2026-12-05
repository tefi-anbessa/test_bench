require "test_helper"

class ComplianceStrategyStepTest < ActiveSupport::TestCase
  def setup
    @workflow = create(:workflow)
    create(:workflow_stage, workflow: @workflow, initial: true)
    @step = create(:compliance_strategy_step, workflow: @workflow)
    @project = create(:project)
  end

  test "workflow_for falls back to the shared standard when the project has no bespoke version" do
    assert_equal @workflow, @step.workflow_for(@project)
  end

  test "workflow_for resolves to the project's own cloned workflow when one exists with a matching code" do
    bespoke = @workflow.clone_for(@project)

    assert_equal bespoke, @step.workflow_for(@project)
  end
end
