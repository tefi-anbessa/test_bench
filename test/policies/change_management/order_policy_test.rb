require 'test_helper'
require 'helpers/test_setup_helpers'
require "helpers/project_resource_policy_test"
module ChangeManagement
  class OrderPolicyTest < ActiveSupport::TestCase
    include TestSetupHelpers
    include ProjectResourcePolicyTest

    setup do
      setup_projects_and_users
      setup_project_resources
      # Same adaptation as ProposalPolicyTest - @resource/@new_resource's
      # discipline delegates through their proposal, wherever the
      # factory happened to pick it.
      @discipline = @resource.discipline
      @other_discipline = @other_resource.discipline
      setup_accredited_users(:designer)
    end

    # See ProposalPolicyTest's own comment - new?/create? are
    # deliberately not shared with edit?/update?'s accreditation here.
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
