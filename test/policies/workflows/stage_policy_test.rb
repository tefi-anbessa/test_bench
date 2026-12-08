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

    @clone = create(:workflow, project: @project, variant_reason: "Needs a bespoke review path")
    @clone_stage = create(:workflow_stage, workflow: @clone)
    @data_controller = create(:user)
    @data_controller.grant(:data_controller, @project)
    @data_controller_other_project = create(:user)
    @data_controller_other_project.grant(:data_controller, @other_project)
  end

  def policy(user, record = @resource)
    user_context = ApplicationPolicy::UserContext.new(user, @project)
    Workflows::StagePolicy.new(user_context, record)
  end

  test 'new?/create? on a global workflow stage are global-admin-only' do
    assert policy(@admin, @new_resource).new?
    assert policy(@admin, @new_resource).create?
  end

  test 'new?/create? on a global workflow stage deny project_admin, data_controller, and everyone else' do
    refute policy(@project_admin, @new_resource).new?
    refute policy(@accredited_user, @new_resource).new?
    refute policy(@team_member, @new_resource).new?
    refute policy(nil, @new_resource).new?
  end

  test 'edit?/update?/destroy? on a global workflow stage are global-admin-only' do
    assert policy(@admin).edit?
    refute policy(@project_admin).edit?
    refute policy(@accredited_user).edit?
    assert policy(@admin).update?
    assert policy(@admin).destroy?
  end

  test 'new?/edit?/update?/destroy? on a project-owned clone stage also allow that project\'s own data_controller/project_admin' do
    new_clone_stage = build(:workflow_stage, workflow: @clone)
    assert policy(@admin, new_clone_stage).new?
    assert policy(@project_admin, new_clone_stage).new?
    assert policy(@data_controller, new_clone_stage).new?

    assert policy(@admin, @clone_stage).edit?
    assert policy(@project_admin, @clone_stage).edit?
    assert policy(@data_controller, @clone_stage).edit?
    assert policy(@data_controller, @clone_stage).update?
    assert policy(@data_controller, @clone_stage).destroy?
  end

  test 'edit? on a project-owned clone stage denies a data_controller of a different project' do
    refute policy(@data_controller_other_project, @clone_stage).edit?
  end

  test 'edit? on a project-owned clone stage denies an unaccredited user' do
    refute policy(@team_member, @clone_stage).edit?
    refute policy(nil, @clone_stage).edit?
  end
end
