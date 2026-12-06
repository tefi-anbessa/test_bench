require 'test_helper'
require 'helpers/test_setup_helpers'

class ComplianceStrategies::StepPolicyTest < ActiveSupport::TestCase
  include TestSetupHelpers

  def setup
    setup_projects_and_users
    @compliance_strategy = create(:compliance_strategy)
    @resource = create(:compliance_strategy_step, compliance_strategy: @compliance_strategy)
    @new_resource = build(:compliance_strategy_step, compliance_strategy: @compliance_strategy)
    @accredited_user = create(:user)
    @accredited_user.grant(:data_controller)
  end

  def policy(user, record = @resource)
    user_context = ApplicationPolicy::UserContext.new(user, @project)
    ComplianceStrategies::StepPolicy.new(user_context, record)
  end

  test 'new?/create? are global-admin-only - no clone exception exists for ComplianceStrategy' do
    assert policy(@admin, @new_resource).new?
  end

  test 'new?/create? deny project_admin and data_controller' do
    refute policy(@project_admin, @new_resource).new?
    refute policy(@accredited_user, @new_resource).new?
  end

  test 'edit?/update?/destroy? are global-admin-only, when unlocked' do
    assert policy(@admin).edit?
    refute policy(@project_admin).edit?
  end

  test 'new?/edit? defer to the parent strategy locked_for_editing? check' do
    create(:doc_type, compliance_strategy: @compliance_strategy)
    assert @compliance_strategy.locked_for_editing?
    refute policy(@admin, @new_resource).new?
    refute policy(@admin).edit?
  end
end
