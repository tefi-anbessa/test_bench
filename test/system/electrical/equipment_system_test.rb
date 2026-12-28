require "application_system_test_case"
require "helpers/tagable_system_tests"
module Electrical
  class EquipmentSystemTest < ApplicationSystemTestCase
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
      @index_fields = %i[equipment_type ingress_protection additional_data notes]

      # List index fields that should have ransack search capability.
      # The generator will only build and test for "contains" predicates (_cont).
      # Don't include numeric or date fields here, add model specific tests for these later in this file if required.
      @search_fields = %i[equipment_type ingress_protection additional_data notes]

      # List all attribute fields that should appear in show.
      @show_fields = %i[equipment_type ingress_protection additional_data notes]

      # List all associations that should have a collapsible card on the show view.
      @show_associations = %i[]

      # List all fields that should appear in forms (usually all).
      # New and edit required separately because some models have read only fields that can't be edited.
      # Set a different valid value for the field if it is required to be unique, otherwise set nil for factory default.
      @new_fields = { equipment_type: nil, ingress_protection: nil, additional_data: nil, notes: nil }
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
