# frozen_string_literal: true
require "test_helper"

# JSON text assigned to a jsonb attribute, as a form's JSON editor submits
# it - see app/models/concerns/jsonb_text_input.rb. Exercised through
# CableType, whose environment_protection/applicable_standard are jsonb.
class JsonbTextInputTest < ActiveSupport::TestCase
  setup do
    @cable_type = create(:electrical_cable_type)
  end

  test "JSON text for an object is saved as that object" do
    @cable_type.update!(environment_protection: '{"water penetration":"protected"}')
    assert_equal({ "water penetration" => "protected" }, @cable_type.reload.environment_protection)
  end

  test "JSON text for an array is saved as that array" do
    @cable_type.update!(applicable_standard: '["IEC 60331","IEC 60332"]')
    assert_equal ["IEC 60331", "IEC 60332"], @cable_type.reload.applicable_standard
  end

  test "an object is saved unchanged" do
    @cable_type.update!(environment_protection: { "termite resistant" => true })
    assert_equal({ "termite resistant" => true }, @cable_type.reload.environment_protection)
  end

  test "blank text is saved as no value" do
    @cable_type.update!(environment_protection: { "uv" => "resistant" })
    @cable_type.update!(environment_protection: "")
    assert_nil @cable_type.reload.environment_protection
  end

  test "text that isn't JSON is invalid, and kept as typed" do
    @cable_type.environment_protection = "{terminals: 12}"
    refute @cable_type.valid?
    assert_equal [I18n.t("errors.messages.invalid")], @cable_type.errors[:environment_protection]
    assert_equal "{terminals: 12}", @cable_type.environment_protection
  end

  test "JSON text for a bare string is invalid" do
    @cable_type.applicable_standard = '"IEC 60331"'
    refute @cable_type.valid?
    assert_equal [I18n.t("errors.messages.invalid")], @cable_type.errors[:applicable_standard]
  end

  test "a discipline's invalid prefix schema has one error, not two" do
    discipline = create(:project).disciplines.first
    discipline.prefix_schema = "not json"
    refute discipline.valid?
    assert_equal [I18n.t("errors.messages.invalid")], discipline.errors[:prefix_schema]
  end
end
