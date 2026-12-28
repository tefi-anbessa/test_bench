require "test_helper"
require 'helpers/tagable_model_tests'
module Instrument
  class PressureGaugeTest < ActiveSupport::TestCase
    include TagableModelTests

    def setup
      setup_common_test_data
      setup_model_specific_data
    end

    def setup_model_specific_data
      # @resource and its tag are already created by setup_common_test_data.
      # Insert model specific test setup here, including relationships with other models.
      # E.g. setup electrical_demand for electrical models.
    end

    test_required_fields(:measurement_type, :range_min, :range_max)
    test_ransackable_search(:notes)
    test_ransackable_association_search(:tag, :notes)
    test_enum_field(:measurement_type, prefix: true, constants_path: "shared_enums.measurement_type")
    test_enum_field(:pressure_unit, prefix: true, constants_path: "shared_enums.pressure_unit")
    test_enum_field(:fluid_phase, prefix: true, constants_path: "shared_enums.fluid_phase")
    test_enum_field(:process_fluid, prefix: true, constants_path: "shared_enums.process_fluid")
    test_enum_field(:accuracy_class, prefix: true, constants_path: "shared_enums.accuracy_class")
    test_enum_field(:dial_size, prefix: true, constants_path: "shared_enums.dial_size")
    test_enum_field(:connection_type, prefix: true, constants_path: "shared_enums.connection_type")
    test_enum_field(:connection_size, prefix: true, constants_path: "shared_enums.connection_size")
    test_enum_field(:case_material, prefix: true, constants_path: "shared_enums.case_material")
    test_enum_field(:wetted_material, prefix: true, constants_path: "shared_enums.wetted_material")
    test_enum_field(:movement_type, prefix: true, constants_path: "shared_enums.movement_type")
    test_enum_field(:fill_fluid, prefix: true, constants_path: "shared_enums.fill_fluid")
    test_enum_translations(:measurement_type, :pressure_unit, :fluid_phase, :process_fluid, :accuracy_class,
      :dial_size, :connection_type, :connection_size, :case_material, :wetted_material, :movement_type, :fill_fluid)
    test_ingress_protection_format
    test_ip_rating_display

    # Insert model specific tests here.
    # E.g. test electrical_demand for electrical models.

    # Exportable (see app/models/concerns/exportable.rb)
    test_export_scope
    test_export_row(:measurement_type, :pressure_unit, :range_min, :range_max, :fluid_phase,
      :process_fluid, :accuracy_class, :dial_size, :connection_type, :connection_size,
      :case_material, :wetted_material, :movement_type, :liquid_filled, :fill_fluid,
      :ingress_protection, :safety_pattern, :accessories, :notes)
  end
end
