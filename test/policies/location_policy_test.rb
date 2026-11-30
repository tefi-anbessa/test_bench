require 'test_helper'
require 'helpers/test_setup_helpers'
require "helpers/project_resource_policy_test"
  class LocationPolicyTest < ActiveSupport::TestCase
    include TestSetupHelpers
    include ProjectResourcePolicyTest

    setup do
      setup_projects_and_users
      setup_project_resources

      # Location has a single required role (Location.required_role),
      # scoped to the project rather than a discipline.
      @accredited_user = create(:user)
      @accredited_user.grant(resource_class.required_role, @project)
      @accredited_user_other_project = create(:user)
      @accredited_user_other_project.grant(resource_class.required_role, @other_project)
    end
  end
