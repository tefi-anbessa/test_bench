require "test_helper"

class WorkflowTest < ActiveSupport::TestCase
  def setup
    @workflow = create(:workflow)
    @draft = create(:workflow_stage, workflow: @workflow, initial: true, required_role: "designer", discipline_code: "J")
    @approved = create(:workflow_stage, workflow: @workflow)
    @submit = create(:workflow_transition, from_stage: @draft, to_stage: @approved, name: "Submit")
    @project = create(:project)
  end

  test "ransackable_attributes search actually filters results" do
    @workflow.update!(name: "Ransack Search Probe")
    other = create(:workflow)

    result = Workflow.ransack(name_eq: "Ransack Search Probe").result

    assert_includes result, @workflow
    refute_includes result, other
  end

  test "ransackable_associations search through stages actually filters results" do
    @draft.update!(name: "Ransack Search Probe")
    other = create(:workflow)

    result = Workflow.ransack(stages_name_eq: "Ransack Search Probe").result

    assert_includes result, @workflow
    refute_includes result, other
  end

  test "variant_reason is required for a project-owned workflow" do
    workflow = build(:workflow, project: @project, variant_reason: nil)
    refute workflow.valid?
    assert_includes workflow.errors[:variant_reason], I18n.t("errors.messages.blank")
  end

  test "variant_reason is not required for a global workflow" do
    workflow = build(:workflow, project: nil, variant_reason: nil)
    assert workflow.valid?
  end

  test "clone_for deep-copies every stage and transition into a new project-owned workflow" do
    clone = @workflow.clone_for(@project, code: "simple_review_variant_1", variant_reason: "Needs a bespoke review path")

    assert clone.persisted?
    assert_equal @project, clone.project
    assert_equal "simple_review_variant_1", clone.code
    assert_equal @workflow, clone.cloned_from
    assert_equal "Needs a bespoke review path", clone.variant_reason
    assert_equal @workflow.stages.count, clone.stages.count

    cloned_draft = clone.stages.find_by(name: @draft.name)
    cloned_approved = clone.stages.find_by(name: @approved.name)
    assert cloned_draft.initial?
    assert_equal "designer", cloned_draft.required_role
    assert_equal "J", cloned_draft.discipline_code
    assert_equal 1, cloned_draft.transitions.count
    assert_equal cloned_approved, cloned_draft.transitions.first.to_stage
  end

  test "clone_for returns an unsaved record with errors, and copies nothing, when variant_reason is blank" do
    clone = @workflow.clone_for(@project, code: "simple_review_variant_1", variant_reason: "")

    refute clone.persisted?
    assert_includes clone.errors[:variant_reason], I18n.t("errors.messages.blank")
    assert_equal 0, @project.workflows.count
  end

  test "editing the clone's stages afterward doesn't affect the original" do
    clone = @workflow.clone_for(@project, code: "simple_review_variant_1", variant_reason: "Needs a bespoke review path")
    clone.stages.find_by(name: @draft.name).update!(required_role: "checker")

    assert_equal "designer", @draft.reload.required_role
  end

  test "suggested_variant_code appends an incrementing number scoped to this original and project" do
    assert_equal "#{@workflow.code}_variant_1", @workflow.suggested_variant_code(@project)

    @workflow.clone_for(@project, code: "#{@workflow.code}_variant_1", variant_reason: "First variant")
    assert_equal "#{@workflow.code}_variant_2", @workflow.suggested_variant_code(@project)
  end

  test "suggested_variant_code is independent per project" do
    other_project = create(:project)
    @workflow.clone_for(@project, code: "#{@workflow.code}_variant_1", variant_reason: "First variant")

    assert_equal "#{@workflow.code}_variant_1", @workflow.suggested_variant_code(other_project)
  end

  test "display_name translates a global workflow whose code has a translation" do
    @workflow.update!(code: "simple_review")
    assert_equal I18n.t("workflow.name.simple_review"), @workflow.display_name
  end

  test "display_name falls back to the stored name for a global workflow with no matching translation" do
    assert_equal @workflow.name, @workflow.display_name
  end

  test "display_name always returns the stored name for a project-owned workflow, even if its code has a translation" do
    clone = @workflow.clone_for(@project, code: "simple_review", variant_reason: "Needs a bespoke review path")
    assert_equal clone.name, clone.display_name
  end
end
