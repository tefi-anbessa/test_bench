require 'test_helper'
require 'helpers/test_setup_helpers'
require "helpers/project_resource_policy_test"
module ChangeManagement
  class ProposalPolicyTest < ActiveSupport::TestCase
    include TestSetupHelpers
    include ProjectResourcePolicyTest

    setup do
      setup_projects_and_users
      setup_project_resources
      # @resource/@new_resource's discipline is wherever the factory
      # happened to pick (project.disciplines.first) - @accredited_user
      # must be granted :designer on that exact discipline, not an
      # arbitrary one, for edit?/update? to actually grant it.
      @discipline = @resource.discipline
      @other_discipline = @other_resource.discipline
      setup_accredited_users(:designer)
    end

    # These two shared tests assume new?/create? share edit?/update?'s
    # accreditation, true for every other ProjectResourcePolicy consumer
    # but deliberately not here - only a project_manager or admin may
    # initiate a Proposal, never the lead discipline's own designer (see
    # docs/ROLES_AND_PERMISSIONS.md's Change Management section and
    # .claude/plans/change-management-engine.md). Replaced below with the
    # actual split.
    undef_method :test_new_allows_admins_and_accredited_users_on_current_project_to_access_new_form
    undef_method :test_create_allows_admins_and_accredited_users_to_create_resource_on_the_current_project

    test "new/create allow a project_manager on the current project, but not the lead discipline's own accredited designer" do
      assert policy(@project_manager, @project, @new_resource).new?
      assert policy(@project_manager, @project, @new_resource).create?
      refute policy(@accredited_user, @project, @new_resource).new?
      refute policy(@accredited_user, @project, @new_resource).create?
    end

    test "new/create still allow admins" do
      assert policy(@admin, @project, @new_resource).new?
      assert policy(@admin, @project, @new_resource).create?
      assert policy(@app_owner, @project, @new_resource).new?
      assert policy(@app_owner, @project, @new_resource).create?
    end
  end
end
