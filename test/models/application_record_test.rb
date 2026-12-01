require "test_helper"

class ApplicationRecordTest < ActiveSupport::TestCase
  test "enum_translation_key prefers the model's own translation when it exists" do
    # construction isn't a shared enum - CableType's own, untouched by
    # issue #21's migrations, so this stays a genuine model-specific case.
    key = CableType.enum_translation_key(:construction, :core)
    assert_equal "activerecord.attributes.cable_type.constructions.core", key
    assert I18n.exists?(key)
  end

  test "enum_translation_key falls back to the shared enums key when no model-specific one exists" do
    key = Instrument::PressureGauge.enum_translation_key(:pressure_unit, :bar)
    assert_equal "activerecord.attributes.enums.pressure_unit.bar", key
    assert I18n.exists?(key)
  end

  test "human_enum_name resolves through the same fallback" do
    assert_equal "bar", Instrument::PressureGauge.human_enum_name(:pressure_unit, :bar)
  end
end
