require 'test_helper'
require 'helpers/test_setup_helpers'

# Not DisciplineResourcePolicyTest - its shared import? test assumes
# resource_class.new(discipline: discipline) works, which only holds for a
# model with a direct belongs_to :discipline. Issue only has
# has_one :discipline, through: :document (no import feature exists for
# Issue anyway - IssuesController has no :import action), so that
# assumption doesn't apply here; this file covers IssuePolicy's actual
# behaviour directly instead.
class IssuePolicyTest < ActiveSupport::TestCase
  include TestSetupHelpers

  def setup
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
    setup_documents
    setup_accredited_users(:designer)
    @resource = create(:issue, document: @document)
    # The compliance_strategy_step factory's default workflow is a single
    # stage with no outgoing transitions - immediately terminal under
    # Issue#workflow_complete?. Give @resource somewhere to go, so the
    # baseline edit?/update? tests below exercise an issue still in
    # progress, not one already read-only - see the dedicated
    # workflow_complete? test for that case.
    create(:workflow_transition, from_stage: @resource.current_stage,
      to_stage: create(:workflow_stage, workflow: @resource.effective_workflow))
    @other_resource = create(:issue, document: @other_document)
    @new_resource = build(:issue, document: @document)

    @data_controller = create(:user)
    @data_controller.grant(:data_controller, @project)
    @data_controller_other_project = create(:user)
    @data_controller_other_project.grant(:data_controller, @other_project)
  end

  def policy(user, project, record = @resource)
    user_context = ApplicationPolicy::UserContext.new(user, project)
    IssuePolicy.new(user_context, record)
  end

  # === Baseline CRUD (inherited from DisciplineResourcePolicy, unchanged) ===

  test "show allows any user with a project role, denies one without" do
    assert policy(@team_member, @project, @resource).show?
    assert policy(@accredited_user, @project, @resource).show?
    refute policy(@regular_user, @project, @resource).show?
    refute policy(nil, @project, @resource).show?
  end

  test "show denies a resource outside the current project" do
    refute policy(@admin, @project, @other_resource).show?
  end

  test "new?/create? allow an accredited (:designer) user or admins on the current project" do
    assert policy(@accredited_user, @project, @new_resource).new?
    assert policy(@admin, @project, @new_resource).new?
    assert policy(@accredited_user, @project, @new_resource).create?
  end

  test "new?/create? deny a team member or a user without project access" do
    refute policy(@team_member, @project, @new_resource).new?
    refute policy(@accredited_user_other_project, @project, @new_resource).new?
  end

  test "edit?/update? allow an accredited (:designer) user, deny a team member" do
    assert policy(@accredited_user, @project, @resource).edit?
    assert policy(@accredited_user, @project, @resource).update?
    refute policy(@team_member, @project, @resource).edit?
  end

  test "edit?/update? deny access once the issue's workflow has reached a terminal stage" do
    terminal_resource = create(:issue, document: @document)
    assert terminal_resource.current_stage.terminal?
    refute policy(@accredited_user, @project, terminal_resource).edit?
    refute policy(@admin, @project, terminal_resource).update?
  end

  test "destroy? is admin-only" do
    assert policy(@admin, @project, @resource).destroy?
    refute policy(@accredited_user, @project, @resource).destroy?
  end

  # === override_workflow? ===
  # Setting/changing the per-issue workflow override is a separate,
  # narrower permission than ordinary edit? - see IssuePolicy#override_workflow?.

  test "override_workflow? allows global admins regardless of project" do
    assert policy(@admin, @project, @resource).override_workflow?
    assert policy(@app_owner, @project, @resource).override_workflow?
  end

  test "override_workflow? allows the project_admin of the issue's own project" do
    assert policy(@project_admin, @project, @resource).override_workflow?
  end

  test "override_workflow? allows a data_controller of the issue's own project" do
    assert policy(@data_controller, @project, @resource).override_workflow?
  end

  test "override_workflow? denies a data_controller of a different project" do
    refute policy(@data_controller_other_project, @project, @resource).override_workflow?
  end

  test "override_workflow? denies an accredited (:designer) user - not a governance role" do
    refute policy(@accredited_user, @project, @resource).override_workflow?
  end

  test "override_workflow? denies a team member" do
    refute policy(@team_member, @project, @resource).override_workflow?
  end

  test "override_workflow? denies a regular user with no role" do
    refute policy(@regular_user, @project, @resource).override_workflow?
  end

  test "override_workflow? denies when no user is signed in" do
    refute policy(nil, @project, @resource).override_workflow?
  end
end
