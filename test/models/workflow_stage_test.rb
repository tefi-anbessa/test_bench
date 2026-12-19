require "test_helper"

class WorkflowStageTest < ActiveSupport::TestCase
  def setup
    @workflow = create(:workflow)
  end

  test "ransackable_attributes search actually filters results" do
    stage = create(:workflow_stage, workflow: @workflow, name: "Ransack Search Probe")
    other = create(:workflow_stage)

    result = Workflows::Stage.ransack(name_eq: "Ransack Search Probe").result

    assert_includes result, stage
    refute_includes result, other
  end

  test "ransackable_associations search through workflow actually filters results" do
    @workflow.update!(name: "Ransack Search Probe")
    stage = create(:workflow_stage, workflow: @workflow)
    other = create(:workflow_stage)

    result = Workflows::Stage.ransack(workflow_name_eq: "Ransack Search Probe").result

    assert_includes result, stage
    refute_includes result, other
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

  test "required_role must be a valid discipline role when present" do
    stage = build(:workflow_stage, workflow: @workflow, required_role: "not_a_role")
    refute stage.valid?
    assert_includes stage.errors[:required_role], I18n.t("errors.messages.inclusion")
  end

  test "required_role accepts any standard discipline role" do
    stage = build(:workflow_stage, workflow: @workflow, required_role: "checker")
    assert stage.valid?
  end

  test "required_role is allowed to be blank - a stage with no outgoing transitions has nobody left to authorize" do
    stage = build(:workflow_stage, workflow: @workflow, required_role: nil)
    assert stage.valid?
  end

  test "required_role also accepts an empty string, not just nil - the form's blank option submits one" do
    stage = build(:workflow_stage, workflow: @workflow, required_role: "")
    assert stage.valid?
  end

  test "required_role_scope defaults to discipline" do
    stage = create(:workflow_stage, workflow: @workflow)
    assert stage.discipline?
  end

  test "required_role accepts a project-scoped role when required_role_scope is project" do
    stage = build(:workflow_stage, workflow: @workflow, required_role_scope: "project", required_role: "project_manager")
    assert stage.valid?
  end

  test "required_role rejects a project-scoped role when required_role_scope is still discipline" do
    stage = build(:workflow_stage, workflow: @workflow, required_role_scope: "discipline", required_role: "project_manager")
    refute stage.valid?
    assert_includes stage.errors[:required_role], I18n.t("errors.messages.inclusion")
  end

  test "required_role rejects a discipline-only role when required_role_scope is project" do
    stage = build(:workflow_stage, workflow: @workflow, required_role_scope: "project", required_role: "checker")
    refute stage.valid?
    assert_includes stage.errors[:required_role], I18n.t("errors.messages.inclusion")
  end

  test "discipline_code must be a standard discipline code when present" do
    stage = build(:workflow_stage, workflow: @workflow, discipline_code: "not_a_code")
    refute stage.valid?
    assert_includes stage.errors[:discipline_code], I18n.t("errors.messages.inclusion")
  end

  test "discipline_code accepts any standard discipline code" do
    stage = build(:workflow_stage, workflow: @workflow, discipline_code: "J")
    assert stage.valid?
  end

  test "discipline_code is allowed to be blank - meaning the issuable's own discipline" do
    stage = build(:workflow_stage, workflow: @workflow, discipline_code: nil)
    assert stage.valid?
  end

  test "discipline_code also accepts an empty string, not just nil - the form's blank option submits one" do
    stage = build(:workflow_stage, workflow: @workflow, discipline_code: "")
    assert stage.valid?
  end

  test "discipline_for resolves to the given project's own Discipline with a matching code" do
    project = create(:project)
    stage = create(:workflow_stage, workflow: @workflow, discipline_code: "J")
    assert_equal project.disciplines.find_by(code: "J"), stage.discipline_for(project)
  end

  test "discipline_for returns nil when discipline_code is blank, project is nil, or there's no match" do
    stage = create(:workflow_stage, workflow: @workflow, discipline_code: nil)
    assert_nil stage.discipline_for(create(:project))

    pinned = create(:workflow_stage, workflow: @workflow, discipline_code: "J")
    assert_nil pinned.discipline_for(nil)

    limited_project = create(:project, discipline_codes: Discipline.standard_options.keys.map(&:to_s) - ["J"])
    assert_nil pinned.discipline_for(limited_project)
  end

  test "display_name translates a stage of a global workflow whose code has a translation" do
    stage = create(:workflow_stage, workflow: @workflow, code: "draft")
    assert_equal I18n.t("workflow.stage.name.draft"), stage.display_name
  end

  test "display_name falls back to the stored name for a global stage with no matching translation" do
    stage = create(:workflow_stage, workflow: @workflow)
    assert_equal stage.name, stage.display_name
  end

  test "display_name doesn't raise for a brand new stage with no workflow set" do
    stage = Workflows::Stage.new
    assert_nil stage.display_name
  end

  test "display_name always returns the stored name for a stage of a project-owned workflow" do
    project = create(:project)
    project_workflow = create(:workflow, project: project, variant_reason: "Needs a bespoke review path")
    stage = create(:workflow_stage, workflow: project_workflow, code: "draft")
    assert_equal stage.name, stage.display_name
  end

  test "terminal? is true for a stage with no outgoing transitions" do
    stage = create(:workflow_stage, workflow: @workflow)
    assert stage.terminal?
  end

  test "terminal? is false for a stage with at least one outgoing transition" do
    stage = create(:workflow_stage, workflow: @workflow)
    create(:workflow_transition, from_stage: stage, to_stage: create(:workflow_stage, workflow: @workflow))
    refute stage.terminal?
  end
end
