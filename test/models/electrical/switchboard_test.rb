# frozen_string_literal: true
require "test_helper"
require 'helpers/tagable_model_tests'

module Electrical
  class SwitchboardTest < ActiveSupport::TestCase
    include TagableModelTests

    def setup
      setup_common_test_data
      @resource.electrical_demand = create(:electrical_demand, demandable: @resource)
      @circuit = create(:electrical_circuit, switchboard: @resource)
    end

    test_required_fields(:voltage_rating, :busbar_rating)
    test_enum_field(:voltage_rating, constants_path: "cable.voltage_rating")

    test "circuit setup must be valid" do
      assert @circuit.valid?
      assert_equal @resource.circuits.count, 1
      assert_equal @resource, @circuit.switchboard
    end

    test "should create switchboard with custom tag attributes" do
      switchboard = nil
      assert_difference ['Electrical::Switchboard.count', 'Tag.count'], 1 do
        switchboard = create(:electrical_switchboard,
          ingress_protection: '22'
        )
      end
      # Check factory default prefix
      assert_equal '22', switchboard.ingress_protection
    end

    test "should create new switchboard through tag update" do
      tag = create(:tag,
        prefix: 'EX',
        serial: 5,
        suffix: "X",
        stage: 9,
        discipline: @resource_discipline
      )

      assert_difference 'Electrical::Switchboard.count', 1 do
        tag.update(tagable: create(:electrical_switchboard, tag: tag,
          ingress_protection: '44'
        ))
      end

      assert tag.tagable.class == Electrical::Switchboard
      assert_equal '44', tag.tagable.ingress_protection
    end

    test "destroy switchboard should destroy associated circuits" do
      # Destroy the switchboard and verify the circuit is also destroyed
      assert_difference 'Electrical::Circuit.count', -1 do
        @resource.destroy
      end
      # Verify the circuit was destroyed
      assert_raises(ActiveRecord::RecordNotFound) { @circuit.reload }
    end

    # Circuit tests
    test "should create switchboard with specified number of circuits" do
      switchboard = create(:electrical_switchboard, :with_circuits, circuits_count: 5)
      assert_equal 5, switchboard.circuits.count

      # Verify all circuits have unique serial numbers between 1 and 36
      serials = switchboard.circuits.pluck(:serial)
      assert_equal serials.uniq, serials, "All circuit serials should be unique"
      assert serials.all? { |s| (1..36).cover?(s) }, "All serials should be between 1 and 36"
      end

    test "should require serial number between 1 and 36" do
      @circuit.serial = 0
      refute @circuit.valid?
      #assert_includes @circuit.errors[:serial], I18n.t('errors.messages.in', count: 1..36)
      
      @circuit.serial = 37
      refute @circuit.valid?
      assert_includes @circuit.errors[:serial], I18n.t('errors.messages.in', count: 1..36)
      
      @circuit.serial = 1
      assert @circuit.valid?
      
      @circuit.serial = 36
      assert @circuit.valid?
    end

    test "should require unique serial number per switchboard" do
      # Use a unique serial number for this test to avoid conflicts with other tests
      test_serial = create(:electrical_circuit, switchboard: @resource, serial: 35)

      # Try to create another circuit with the same serial on the same switchboard
      duplicate_circuit = build(:electrical_circuit, switchboard: @resource, serial: test_serial.serial)
      refute duplicate_circuit.valid?
      assert_includes duplicate_circuit.errors[:serial], I18n.t('errors.messages.taken')

      # Should allow same serial on a different switchboard
      other_tag = create(:tag, discipline: @resource_discipline)
      other_switchboard = create(:electrical_switchboard, tag: other_tag)
      other_circuit = build(:electrical_circuit, switchboard: other_switchboard, serial: test_serial.serial)
      assert other_circuit.valid?
    end

    test "destroy circuit should nullify cable feeder reference" do
      circuit = create(:electrical_circuit, switchboard: @resource)
      cable_tag = create(:tag, discipline: @resource_discipline, prefix: "EC")
      cable = create(:cable, tag: cable_tag, from: circuit)

      # Only the circuit count should decrease
      assert_difference 'Electrical::Circuit.count', -1 do
        assert_no_difference ['Cable.count'] do
          circuit.destroy
        end
      end

      # Check that cable still exists but its from reference is nullified
      assert_nil cable.reload.from_id
    end

    # Exportable (see .claude/plans/export-engine.md and app/models/concerns/exportable.rb)
    test "export_scope returns only switchboards belonging to the given discipline" do
      other_switchboard = create(:electrical_switchboard)

      scope = Electrical::Switchboard.export_scope(@resource_discipline)

      assert_includes scope, @resource
      assert_includes scope, @resource2
      refute_includes scope, other_switchboard
    end

    test "export_row returns a stable id and the switchboard's exportable fields" do
      row = @resource.export_row

      assert_equal @resource.id, row["id"]
      assert_equal @resource.full_tag, row["tag"]
      assert_equal @resource.voltage_rating, row["voltage_rating"]
      assert_equal @resource.busbar_rating, row["busbar_rating"]
      assert_equal @resource.busbar_fault_rating, row["busbar_fault_rating"]
      assert_equal @resource.busbar_fault_duration, row["busbar_fault_duration"]
      assert_equal @resource.ingress_protection, row["ingress_protection"]
      assert_equal @resource.circuits.count, row["circuit_count"]
      assert_equal @resource.cable_entry, row["cable_entry"]
      assert_equal @resource.incomer_protection, row["incomer_protection"]
      assert_equal @resource.metering, row["metering"]
      assert_equal @resource.neutral_bar_connections, row["neutral_bar_connections"]
      assert_equal @resource.earth_bar_connections, row["earth_bar_connections"]
      assert_equal @resource.notes, row["notes"]
    end

    test "export_row's circuit_count reflects the switchboard's actual number of circuits" do
      assert_equal 1, @resource.export_row["circuit_count"]

      create(:electrical_circuit, switchboard: @resource, serial: (@circuit.serial % 36) + 1)

      assert_equal 2, @resource.export_row["circuit_count"]
    end

    test "factory should create multiple circuits with unique serial numbers" do
      # Create 3 circuits on the same switchboard
      circuits = create_list(:electrical_circuit, 3, switchboard: @resource)
      
      # Get all serial numbers and ensure they're unique
      serials = circuits.map(&:serial)
      assert_equal serials.uniq, serials, "Expected all serial numbers to be unique"
      
      # All serials should be between 1 and 36
      assert serials.all? { |s| (1..36).cover?(s) }, "All serials should be between 1 and 36"
    end
  end
end
