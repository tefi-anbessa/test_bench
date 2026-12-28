require "test_helper"
require 'helpers/tagable_model_tests'
module Instrument
  class TemperatureGaugeTest < ActiveSupport::TestCase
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

    test_required_fields(:sensor_type, :range_min, :range_max)
    test_enum_field(:sensor_type, prefix: true, constants_path: "shared_enums.sensor_type")
    test_enum_field(:temperature_unit, prefix: true, constants_path: "shared_enums.temperature_unit")
    test_enum_field(:stem_length, prefix: true)
    test_enum_field(:stem_type, prefix: true)
    test_enum_field(:dial_size, prefix: true, constants_path: "shared_enums.dial_size")
    test_enum_field(:connection_type, prefix: true, constants_path: "shared_enums.connection_type")
    test_enum_field(:connection_size, prefix: true, constants_path: "shared_enums.connection_size")
    test_enum_field(:case_material, prefix: true, constants_path: "shared_enums.case_material")
    test_enum_field(:wetted_material, prefix: true, constants_path: "shared_enums.wetted_material")
    test_enum_translations(:sensor_type, :temperature_unit, :stem_length, :stem_type, :dial_size, :connection_type, :connection_size, :case_material, :wetted_material)
    test_ransackable_search(:ingress_protection, value: "44")
    test_ransackable_association_search(:tag, :notes)
    test_ingress_protection_format
    test_ip_rating_display

    # Exportable (see app/models/concerns/exportable.rb)
    test "export_scope returns only temperature_gauges belonging to the given discipline" do
      other_resource = create(:instrument_temperature_gauge)

      scope = Instrument::TemperatureGauge.export_scope(@resource_discipline)

      assert_includes scope, @resource
      assert_includes scope, @resource2
      refute_includes scope, other_resource
    end

    test "export_row returns a stable id and the temperature_gauge's exportable fields" do
      row = @resource.export_row

      assert_equal @resource.id, row["id"]
      assert_equal @resource.full_tag, row["tag"]
      assert_equal @resource.sensor_type, row["sensor_type"]
      assert_equal @resource.temperature_unit, row["temperature_unit"]
      assert_equal @resource.range_min, row["range_min"]
      assert_equal @resource.range_max, row["range_max"]
      assert_equal @resource.stem_length, row["stem_length"]
      assert_equal @resource.stem_type, row["stem_type"]
      assert_equal @resource.dial_size, row["dial_size"]
      assert_equal @resource.connection_type, row["connection_type"]
      assert_equal @resource.connection_size, row["connection_size"]
      assert_equal @resource.case_material, row["case_material"]
      assert_equal @resource.wetted_material, row["wetted_material"]
      assert_equal @resource.ingress_protection, row["ingress_protection"]
      assert_equal @resource.accessories, row["accessories"]
      assert_equal @resource.notes, row["notes"]
    end

    # Insert model specific tests here.
    # E.g. test electrical_demand for electrical models.

  end
end
