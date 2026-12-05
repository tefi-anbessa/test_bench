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

  test 'new?/create? allow admins, project_admin, and accredited data_controllers' do
    assert policy(@admin, @new_resource).new?
    assert policy(@app_owner, @new_resource).new?
    assert policy(@project_admin, @new_resource).new?
    assert policy(@accredited_user, @new_resource).new?
    assert policy(@admin, @new_resource).create?
  end

  test 'new?/create? deny everyone else' do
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

  test 'clone_to_project? matches create? (broader than edit?)' do
    assert policy(@accredited_user, @new_resource).clone_to_project?
    refute policy(@team_member, @new_resource).clone_to_project?
  end
end
