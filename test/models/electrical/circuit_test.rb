require "test_helper"
require 'helpers/model_test_macros'

class CircuitTest < ActiveSupport::TestCase
  include ModelTestMacros

  # Overrides for the test_export_scope/test_export_row macros (see
  # test/helpers/model_test_macros.rb) - Circuit isn't a Tagable model,
  # so it has no @resource/@resource_discipline from setup_common_test_data.
  def export_resource
    @circuit
  end

  def export_discipline
    @discipline
  end

  def setup
    @project = create(:project)
    @discipline = @project.disciplines.find_by(name: "Electrical")
    @tag = create(:tag, discipline: @discipline)
    @switchboard = create(:electrical_switchboard, tag: @tag)
    @circuit = create(:electrical_circuit, switchboard: @switchboard)
  end

  test_ransackable_search(:notes)
  test_ransackable_association_search(:switchboard, :notes)

  test "setup should be valid" do
    assert @circuit.valid?
    assert @switchboard.circuits.include?(@circuit)
    assert (1..36).cover?(@circuit.serial), "Serial should be between 1 and 36"
    assert_equal 'L1', @circuit.phase
    assert_equal 'MCB', @circuit.device
    assert_equal 1, @circuit.poles
    assert_equal 'B', @circuit.curve
    assert_equal 16.0, @circuit.rating
    assert_equal 'None', @circuit.elcb
    assert_equal false, @circuit.contactor
  end

  test "factory default should create valid circuit with full chain of associations" do
    circuit = create(:electrical_circuit)
    assert circuit.valid?
    assert circuit.switchboard.valid?
    assert circuit.switchboard.tag.valid?
    assert circuit.switchboard.tag.discipline.valid?
    assert circuit.switchboard.tag.discipline.project.valid?
  end

  test "should require serial number between 1 and 36" do
    @circuit.serial = 0
    refute @circuit.valid?
    #assert_includes @circuit.errors[:serial], I18n.t('errors.messages.in', count: 1..36)
    
    @circuit.serial = 37
    refute @circuit.valid?
    puts "#{@circuit.serial}"
    assert_includes @circuit.errors[:serial], I18n.t('errors.messages.in', count: 1..36)
    
    @circuit.serial = 1
    assert @circuit.valid?
    
    @circuit.serial = 36
    assert @circuit.valid?
  end

  test "should require unique serial number per switchboard" do
    # Use a unique serial number for this test to avoid conflicts with other tests
    test_serial = create(:electrical_circuit, switchboard: @switchboard, serial: 35)

    # Try to create another circuit with the same serial on the same switchboard
    duplicate_circuit = build(:electrical_circuit, switchboard: @switchboard, serial: test_serial.serial)
    refute duplicate_circuit.valid?
    assert_includes duplicate_circuit.errors[:serial], I18n.t('errors.messages.taken')

    # Should allow same serial on a different switchboard
    other_tag = create(:tag, discipline: @discipline)
    other_switchboard = create(:electrical_switchboard, tag: other_tag)
    other_circuit = build(:electrical_circuit, switchboard: other_switchboard, serial: test_serial.serial)
    assert other_circuit.valid?
  end

  test "destroy circuit should nullify cable feeder reference" do
    circuit = create(:electrical_circuit, switchboard: @switchboard)
    cable_tag = create(:tag, discipline: @discipline)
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

  test "factory should create multiple circuits with unique serial numbers" do
    # Create 3 circuits on the same switchboard
    circuits = create_list(:electrical_circuit, 3, switchboard: @switchboard)
    
    # Get all serial numbers and ensure they're unique
    serials = circuits.map(&:serial)
    assert_equal serials.uniq, serials, "Expected all serial numbers to be unique"
    
    # All serials should be between 1 and 36
    assert serials.all? { |s| (1..36).cover?(s) }, "All serials should be between 1 and 36"
  end

  test "factory should enforce unique serial numbers per switchboard" do
    # Create a new switchboard for this test to avoid conflicts with other tests
    test_tag = create(:tag, project: @project, discipline: @discipline)
    test_switchboard = create(:electrical_switchboard, tag: test_tag)

    # First, create a circuit with serial 1 on the test switchboard
    create(:electrical_circuit, switchboard: test_switchboard, serial: 1)

    # Try to create another circuit with the same serial on the same switchboard
    duplicate_circuit = build(:electrical_circuit, switchboard: test_switchboard, serial: 1)
    refute duplicate_circuit.valid?, "Should not allow duplicate serial on same switchboard"
    assert_includes duplicate_circuit.errors[:serial], I18n.t('errors.messages.taken')

    # Should be able to create on a different switchboard with the same serial
    other_tag = create(:tag, project: @project, discipline: @discipline)
    other_switchboard = create(:electrical_switchboard, tag: other_tag)
    other_circuit = build(:electrical_circuit, switchboard: other_switchboard, serial: 1)
    assert other_circuit.valid?, "Should allow same serial on different switchboard"
  end
   
  test "should use switchboard tag and circuit serial for label" do

    tag = create(:tag,
      prefix: 'EX',
      serial: 5,
      suffix: "Y",
      discipline: @discipline
    )
    switchboard = create(:electrical_switchboard, tag: tag)
    assert_equal "EX0005Y", switchboard.label
    circuit = switchboard.circuits.create(
      serial: 1
    )
    assert_equal "#01", circuit.label
    assert_equal "EX0005Y #01", circuit.long_label
  end

  # Exportable (see app/models/concerns/exportable.rb). "tag" is the
  # switchboard's own full_tag, shared by every circuit on it - see
  # Circuit#full_tag's delegation.
  test_export_scope
  test_export_row(:serial, :phase, :device, :poles, :curve, :rating, :elcb, :contactor, :notes)
end
