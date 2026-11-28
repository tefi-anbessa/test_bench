require 'test_helper'
require 'helpers/test_setup_helpers'
require "helpers/project_resource_policy_test"
  class LocationPolicyTest < ActiveSupport::TestCase
    include TestSetupHelpers
    include ProjectResourcePolicyTest

    setup do
      setup_projects_and_users
      setup_project_resources
    end
  end
