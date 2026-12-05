require 'test_helper'
require 'helpers/test_setup_helpers'

class Workflows::StagePolicyTest < ActiveSupport::TestCase
  include TestSetupHelpers

  def setup
    setup_projects_and_users
    @workflow = create(:workflow)
    @resource = create(:workflow_stage, workflow: @workflow)
    @new_resource = build(:workflow_stage, workflow: @workflow)
    @accredited_user = create(:user)
    @accredited_user.grant(:data_controller)
  end

  def policy(user, record = @resource)
    user_context = ApplicationPolicy::UserContext.new(user, @project)
    Workflows::StagePolicy.new(user_context, record)
  end

  test 'new?/create? allow admins, project_admin, and accredited data_controllers' do
    assert policy(@admin, @new_resource).new?
    assert policy(@project_admin, @new_resource).new?
    assert policy(@accredited_user, @new_resource).new?
    assert policy(@admin, @new_resource).create?
  end

  test 'new?/create? deny everyone else' do
    refute policy(@team_member, @new_resource).new?
    refute policy(nil, @new_resource).new?
  end

  test 'edit?/update?/destroy? are global-admin-only' do
    assert policy(@admin).edit?
    refute policy(@project_admin).edit?
    refute policy(@accredited_user).edit?
    assert policy(@admin).update?
    assert policy(@admin).destroy?
  end
end
