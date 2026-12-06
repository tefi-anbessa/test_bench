require 'test_helper'
require 'helpers/test_setup_helpers'

class WorkflowPolicyTest < ActiveSupport::TestCase
  include TestSetupHelpers

  def setup
    setup_projects_and_users
    @resource = create(:workflow)
    @new_resource = build(:workflow)
    @accredited_user = create(:user)
    @accredited_user.grant(:data_controller)
  end

  def policy(user, record = @resource)
    user_context = ApplicationPolicy::UserContext.new(user, @project)
    WorkflowPolicy.new(user_context, record)
  end

  test 'index? is available to all users' do
    assert policy(@admin).index?
    assert policy(@regular_user).index?
  end

  test 'index? denies unauthenticated' do
    refute policy(nil).index?
  end

  test 'show? allows all users' do
    assert policy(@regular_user).show?
  end

  test 'new?/create? (a brand new global workflow) are global-admin-only' do
    assert policy(@admin, @new_resource).new?
    assert policy(@app_owner, @new_resource).new?
    assert policy(@admin, @new_resource).create?
  end

  test 'new?/create? deny everyone else, including project_admin and data_controller' do
    refute policy(@project_admin, @new_resource).new?
    refute policy(@accredited_user, @new_resource).new?
    refute policy(@team_member, @new_resource).new?
    refute policy(@regular_user, @new_resource).new?
    refute policy(nil, @new_resource).new?
  end

  test 'edit?/update?/destroy? are global-admin-only' do
    assert policy(@admin).edit?
    assert policy(@app_owner).edit?
    refute policy(@project_admin).edit?
    refute policy(@accredited_user).edit?
    refute policy(@team_member).edit?
    refute policy(nil).edit?
  end

  test 'clone_to_project? (the coarse "at all" gate) allows any project_admin/data_controller, anywhere' do
    assert policy(@accredited_user, @new_resource).clone_to_project?
    assert policy(@project_admin, @new_resource).clone_to_project?
    refute policy(@team_member, @new_resource).clone_to_project?
  end

  def array_policy(user, workflow, project)
    user_context = ApplicationPolicy::UserContext.new(user, @project)
    WorkflowPolicy.new(user_context, [workflow, project])
  end

  test 'clone_to_project_for? (the real check) is scoped to the specific target project' do
    data_controller = create(:user)
    data_controller.grant(:data_controller, @project)

    assert array_policy(@admin, @resource, @project).clone_to_project_for?
    assert array_policy(@project_admin, @resource, @project).clone_to_project_for?
    assert array_policy(data_controller, @resource, @project).clone_to_project_for?
  end

  test 'clone_to_project_for? denies a project_admin/data_controller of a different project' do
    other_project_admin = create(:user)
    other_project_admin.grant(:project_admin, @other_project)
    other_data_controller = create(:user)
    other_data_controller.grant(:data_controller, @other_project)

    refute array_policy(other_project_admin, @resource, @project).clone_to_project_for?
    refute array_policy(other_data_controller, @resource, @project).clone_to_project_for?
  end

  test 'edit?/update?/destroy? on a project-owned clone also allow that project\'s own data_controller/project_admin' do
    data_controller = create(:user)
    data_controller.grant(:data_controller, @project)
    clone = create(:workflow, project: @project, variant_reason: "Needs a bespoke review path")

    assert policy(@admin, clone).edit?
    assert policy(@project_admin, clone).edit?
    assert policy(data_controller, clone).edit?
    assert policy(data_controller, clone).update?
    assert policy(data_controller, clone).destroy?
  end

  test 'edit? on a project-owned clone denies a data_controller of a different project' do
    other_data_controller = create(:user)
    other_data_controller.grant(:data_controller, @other_project)
    clone = create(:workflow, project: @project, variant_reason: "Needs a bespoke review path")

    refute policy(other_data_controller, clone).edit?
  end
end
