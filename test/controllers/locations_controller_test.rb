# frozen_string_literal: true
require "helpers/controller_test_helper"
require "helpers/tagable_controller_tests"
  class LocationsControllerTest < ActionController::TestCase
    include Devise::Test::ControllerHelpers

    include ControllerTestHelper
    setup do
      @nesting = :project
      setup_controller_test # In test/helpers/controller_test_helper.rb or test/helpers/tagable_controller_tests

      # Set up in and out of scope instances of location
      @resource = create(:location, project: @project)
      @other_resource = create(:location, project: @other_project)
    end

    private

      # Set the expected params for a valid resource
      def create_params
        {
          name: "Location Name",
					description: nil,
					exposure: "other",
					exposure_notes: nil,
					corrosivity: "other",
					corrosivity_notes: nil
        }
      end

      # Set invalid resource param for tests.
      def invalid_param
        { }  # Set an invalid value for an attribute.
      end

      # Nominate an attribute to get changed during update tests.
      def update_attribute_name
        # Set one attribute name as a symbol
      end

      # Nominate a valid value to update the attribute to, observe the correct type.
      def updated_attribute_value
        "new_value"
      end
  end
