# frozen_string_literal: true
require "test_helper"
require "helpers/tagable_controller_tests"
module Instrument
  class TemperatureGaugesControllerTest < ActionController::TestCase
    include TagableControllerTests
    include Devise::Test::ControllerHelpers
    tests TagablesController

    def tagable_type
      "Instrument::TemperatureGauge"
    end

    setup do
      setup_tagables_controller_test
    end

    private

      # Set the expected params for a valid resource
      def create_params
        {
          sensor_type: "bimetallic",
					temperature_unit: "celsius",
					range_min: 0.0,
					range_max: 100.0,
					stem_length: "mm100",
					stem_type: "straight",
					dial_size: "mm100",
					connection_type: "npt",
					connection_size: "in_1_2",
					case_material: "stainless_steel",
					wetted_material: "ss316",
					ingress_protection: "65",
					accessories: "{\"Thermowell\":\"Required\"}",
					notes: Faker::Lorem.paragraph(sentence_count: 2)
        }
      end

      # Set invalid resource param for tests.
      def invalid_param
        { sensor_type: "nil" }  # Set an invalid value for an attribute.
      end

      # Nominate an attribute to get changed during update tests.
      def update_attribute_name
        :range_min
      end

      # Nominate a valid value to update the attribute to, observe the correct type.
      def updated_attribute_value
        50.0
      end
  end
end
