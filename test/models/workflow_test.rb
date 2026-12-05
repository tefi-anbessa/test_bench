require "test_helper"

class WorkflowTest < ActiveSupport::TestCase
  def setup
    @workflow = create(:workflow)
    @draft = create(:workflow_stage, workflow: @workflow, initial: true, required_role: "designer", discipline_code: "J")
    @approved = create(:workflow_stage, workflow: @workflow)
    @submit = create(:workflow_transition, from_stage: @draft, to_stage: @approved, name: "Submit")
    @project = create(:project)
  end

  test "clone_for deep-copies every stage and transition into a new project-owned workflow with the same code" do
    clone = @workflow.clone_for(@project)

    assert_equal @project, clone.project
    assert_equal @workflow.code, clone.code
    assert_equal @workflow.stages.count, clone.stages.count

    cloned_draft = clone.stages.find_by(name: @draft.name)
    cloned_approved = clone.stages.find_by(name: @approved.name)
    assert cloned_draft.initial?
    assert_equal "designer", cloned_draft.required_role
    assert_equal "J", cloned_draft.discipline_code
    assert_equal 1, cloned_draft.transitions.count
    assert_equal cloned_approved, cloned_draft.transitions.first.to_stage
  end

  test "editing the clone's stages afterward doesn't affect the original" do
    clone = @workflow.clone_for(@project)
    clone.stages.find_by(name: @draft.name).update!(required_role: "checker")

    assert_equal "designer", @draft.reload.required_role
  end
end
