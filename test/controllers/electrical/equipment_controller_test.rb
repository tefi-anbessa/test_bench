# frozen_string_literal: true
require "test_helper"
require "helpers/tagable_controller_tests"
module Electrical
  class EquipmentControllerTest < ActionController::TestCase
    include TagableControllerTests
    include Devise::Test::ControllerHelpers
    tests TagablesController

    def tagable_type
      "Electrical::Equipment"
    end

    setup do
      setup_tagables_controller_test
    end

    private

      # Set the expected params for a valid resource
      def create_params
        {
          equipment_type: "UPS",
					ingress_protection: "00",
					additional_data: "{\"power_rating_kva\":10,\"power_rating_kw\":8,\"input_voltage\":\"400V 3-phase\",\"output_voltage\":\"400V 3-phase\",\"battery_autonomy_minutes\":15,\"topology\":\"double_conversion\"}",
					notes: "Test notes"
        }
      end

      # Set invalid resource param for tests.
      def invalid_param
        { ingress_protection: "99" }  # Set an invalid value for an attribute.
      end

      # Nominate an attribute to get changed during update tests.
      def update_attribute_name
        :notes
      end

      # Nominate a valid value to update the attribute to, observe the correct type.
      def updated_attribute_value
        "Updated notes"
      end
  end
end
