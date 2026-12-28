require "test_helper"
require 'helpers/tagable_model_tests'
module Electrical
  class EquipmentTest < ActiveSupport::TestCase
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

    test_required_fields(:equipment_type)
    test_ransackable_search(:equipment_type)
    test_ransackable_association_search(:tag, :notes)
    test_ingress_protection_format
    test_ip_rating_display

    # Exportable (see app/models/concerns/exportable.rb)
    test "export_scope returns only equipment belonging to the given discipline" do
      other_resource = create(:electrical_equipment)

      scope = Electrical::Equipment.export_scope(@resource_discipline)

      assert_includes scope, @resource
      assert_includes scope, @resource2
      refute_includes scope, other_resource
    end

    test "export_row returns a stable id and the equipment's exportable fields" do
      row = @resource.export_row

      assert_equal @resource.id, row["id"]
      assert_equal @resource.full_tag, row["tag"]
      assert_equal @resource.equipment_type, row["equipment_type"]
      assert_equal @resource.ingress_protection, row["ingress_protection"]
      assert_equal @resource.additional_data, row["additional_data"]
      assert_equal @resource.notes, row["notes"]
    end

    # Insert model specific tests here.
    # E.g. test electrical_demand for electrical models.

  end
end
