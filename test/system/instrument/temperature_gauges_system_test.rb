require "application_system_test_case"
require "helpers/tagable_system_tests"
module Instrument
  class TemperatureGaugesSystemTest < ApplicationSystemTestCase
    include Devise::Test::IntegrationHelpers
    include Warden::Test::Helpers
    include TagableSystemTests

    setup do
      setup_common_tagable_data
      setup_model_specific_data
    end

    def setup_model_specific_data

      # List fields that should appear in index.
      # The generator will include test for sort link header for each included field,
      # and test for an appropriate value field for the type.
      @index_fields = %i[sensor_type temperature_unit range_min range_max stem_length stem_type dial_size connection_type connection_size case_material wetted_material ingress_protection accessories notes]

      # List index fields that should have ransack search capability.
      # The generator will only build and test for "contains" predicates (_cont).
      # Don't include numeric or date fields here, add model specific tests for these later in this file if required.
      @search_fields = %i[sensor_type temperature_unit stem_length stem_type dial_size connection_type connection_size case_material wetted_material ingress_protection accessories notes]

      # List all attribute fields that should appear in show.
      @show_fields = %i[sensor_type temperature_unit range_min range_max stem_length stem_type dial_size connection_type connection_size case_material wetted_material ingress_protection accessories notes]

      # List all associations that should have a collapsible card on the show view.
      @show_associations = %i[]

      # List all fields that should appear in forms (usually all).
      # New and edit required separately because some models have read only fields that can't be edited.
      # Set a different valid value for the field if it is required to be unique, otherwise set nil for factory default.
      @new_fields = { sensor_type: nil, temperature_unit: nil, range_min: nil, range_max: nil, stem_length: nil, stem_type: nil, dial_size: nil, connection_type: nil, connection_size: nil, case_material: nil, wetted_material: nil, ingress_protection: nil, accessories: nil, notes: nil }
      @edit_fields = @new_fields

      # Set an attribute/s to be modified in edit test.
      # Only working with string/text fields at present.
      @edit_attributes = { notes: "Updated value" }
    end

    def fill_in_model_specific_fields
      # Code for filling in any fields that don't follow the assumed pattern of the field type.
      # E.g. numeric fields with a drop down selector.
    end
  end
end
