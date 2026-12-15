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

    @clone = create(:workflow, project: @project, variant_reason: "Needs a bespoke review path")
    @clone_stage = create(:workflow_stage, workflow: @clone)
    @clone_transition = create(:workflow_transition, from_stage: @clone_stage,
      to_stage: create(:workflow_stage, workflow: @clone))
    @data_controller = create(:user)
    @data_controller.grant(:data_controller, @project)
  end

  def policy(user, transition)
    user_context = ApplicationPolicy::UserContext.new(user, @project)
    Workflows::TransitionPolicy.new(user_context, [@issue, transition])
  end

  test "a stage with its own discipline pin checks that discipline's role-holders, not the issuable's own" do
    # @project has every standard discipline by default (see the :project
    # factory) - "J" (Instrument) is a different one than @discipline's
    # own code ("E", Electrical).
    instrumentation = @project.disciplines.find_by!(code: "J")
    instrumentation_checker = create(:user)
    instrumentation_checker.grant(:checker, instrumentation)
    pinned = create(:workflow_stage, workflow: @workflow, required_role: "checker", discipline_code: "J")
    cross_discipline = create(:workflow_transition, from_stage: pinned, to_stage: @approved)
    @issue.update_columns(current_stage_id: pinned.id)

    assert policy(instrumentation_checker, cross_discipline).perform?
    # @checker is accredited checker on @discipline (Electrical, the
    # issue's own) - not on the pinned stage's discipline.
    refute policy(@checker, cross_discipline).perform?
  end

  test "a stage with a discipline pin whose project has excluded that standard discipline falls back to the issuable's own" do
    # :project defaults to every standard discipline - build one that
    # deliberately excludes "PIP" (Piping), so stage.discipline_for(project)
    # has nothing to resolve to and perform? falls back to the issuable's
    # own discipline instead.
    limited_project = create(:project, discipline_codes: Discipline.standard_options.keys.map(&:to_s) - ["PIP"])
    limited_discipline = limited_project.disciplines.find_by!(code: "E")
    limited_document = create(:document, discipline: limited_discipline)
    step = create(:compliance_strategy_step, workflow: @workflow)
    pinned = create(:workflow_stage, workflow: @workflow, required_role: "checker", discipline_code: "PIP")
    transition = create(:workflow_transition, from_stage: pinned, to_stage: @approved)
    limited_issue = create(:issue, document: limited_document, compliance_strategy_step: step, current_stage: pinned)

    limited_checker = create(:user)
    limited_checker.grant(:checker, limited_discipline)
    user_context = ApplicationPolicy::UserContext.new(limited_checker, limited_project)
    assert Workflows::TransitionPolicy.new(user_context, [limited_issue, transition]).perform?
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

  test "a project_admin of the issuable's project can always fire the transition" do
    assert policy(@project_admin, @submit).perform?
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

  # === Project-scoped stages (required_role_scope: "project") ===
  # Needed for a stage whose decision-maker is a project-level role
  # (e.g. project_manager), not a discipline-level one - see
  # ChangeManagement::Request's own intake workflow. Resolves against
  # the issuable's #project instead of a discipline.

  test "a project-scoped stage checks the issuable's project, not any discipline" do
    project_scoped = create(:workflow_stage, workflow: @workflow,
      required_role_scope: "project", required_role: "project_manager")
    transition = create(:workflow_transition, from_stage: project_scoped, to_stage: @approved)
    @issue.update_columns(current_stage_id: project_scoped.id)

    project_manager = create(:user)
    project_manager.grant(:project_manager, @project)
    assert policy(project_manager, transition).perform?
    # @accredited_user is a designer on @discipline, not a project_manager
    # on @project.
    refute policy(@accredited_user, transition).perform?
  end

  test "data_controller is ambiguous between scopes - a project-level grant doesn't satisfy a discipline-scoped requirement" do
    # @data_controller (see setup) only holds data_controller at the
    # project level - "data_controller" is a valid required_role under
    # both scopes (see config/constants/role.yml), so this guards against
    # perform? ever resolving a discipline-scoped stage against the
    # issuable's project instead of its discipline.
    discipline_scoped = create(:workflow_stage, workflow: @workflow,
      required_role_scope: "discipline", required_role: "data_controller")
    transition = create(:workflow_transition, from_stage: discipline_scoped, to_stage: @approved)
    @issue.update_columns(current_stage_id: discipline_scoped.id)

    refute policy(@data_controller, transition).perform?
  end

  # === CRUD (new?/create?/edit?/update?/destroy?) ===
  # Managing the transition *definition* itself, not firing it - see the
  # class comment. Same matrix as Workflows::StagePolicy.

  def crud_policy(user, record)
    user_context = ApplicationPolicy::UserContext.new(user, @project)
    Workflows::TransitionPolicy.new(user_context, record)
  end

  test "new?/create? on a global workflow's transition are global-admin-only" do
    new_transition = build(:workflow_transition, from_stage: @draft)
    assert crud_policy(@admin, new_transition).new?
    assert crud_policy(@admin, new_transition).create?
    refute crud_policy(@project_admin, new_transition).new?
    refute crud_policy(@accredited_user, new_transition).new?
  end

  test "new?/create? on a project-owned clone's transition also allow that project's own data_controller/project_admin" do
    new_clone_transition = build(:workflow_transition, from_stage: @clone_stage)
    assert crud_policy(@admin, new_clone_transition).new?
    assert crud_policy(@project_admin, new_clone_transition).new?
    assert crud_policy(@data_controller, new_clone_transition).new?
  end

  test "edit?/update?/destroy? on a global workflow's transition are global-admin-only" do
    assert crud_policy(@admin, @submit).edit?
    refute crud_policy(@project_admin, @submit).edit?
    refute crud_policy(@accredited_user, @submit).edit?
  end

  test "edit?/update?/destroy? on a project-owned clone's transition also allow that project's own data_controller/project_admin" do
    assert crud_policy(@admin, @clone_transition).edit?
    assert crud_policy(@project_admin, @clone_transition).edit?
    assert crud_policy(@data_controller, @clone_transition).edit?
    assert crud_policy(@data_controller, @clone_transition).update?
    assert crud_policy(@data_controller, @clone_transition).destroy?
  end

  test "edit? on a project-owned clone's transition denies an unaccredited user" do
    refute crud_policy(@regular_user, @clone_transition).edit?
    refute crud_policy(nil, @clone_transition).edit?
  end
end
