require 'test_helper'
require 'helpers/test_setup_helpers'

class ComplianceStrategyPolicyTest < ActiveSupport::TestCase
  include TestSetupHelpers

  def setup
    setup_projects_and_users
    @resource = create(:compliance_strategy)
    @new_resource = build(:compliance_strategy)
    @accredited_user = create(:user)
    @accredited_user.grant(:data_controller)
  end

  def policy(user, record = @resource)
    user_context = ApplicationPolicy::UserContext.new(user, @project)
    ComplianceStrategyPolicy.new(user_context, record)
  end

  test 'index?/show? are available to all users' do
    assert policy(@regular_user).index?
    assert policy(@regular_user).show?
  end

  test 'new?/create? are global-admin-only - no clone exception exists for ComplianceStrategy' do
    assert policy(@admin, @new_resource).new?
    assert policy(@app_owner, @new_resource).new?
  end

  test 'new?/create? deny everyone else, including project_admin and data_controller' do
    refute policy(@project_admin, @new_resource).new?
    refute policy(@accredited_user, @new_resource).new?
    refute policy(@team_member, @new_resource).new?
    refute policy(nil, @new_resource).new?
  end

  test 'edit?/update?/destroy? are global-admin-only, when unlocked' do
    assert policy(@admin).edit?
    refute policy(@project_admin).edit?
    assert policy(@admin).update?
    assert policy(@admin).destroy?
  end

  test 'edit?/update?/destroy? are denied once locked, even for admins' do
    doc_type = create(:doc_type, compliance_strategy: @resource)
    assert @resource.locked_for_editing?
    refute policy(@admin).edit?
    refute policy(@admin).update?
    refute policy(@admin).destroy?
  end
end
