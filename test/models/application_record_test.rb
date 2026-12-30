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

  test "enum_label translates where a translation exists, else shows the key" do
    I18n.with_locale(:th) do
      assert_equal I18n.t("activerecord.attributes.enums.frequency.other"), Project.enum_label(:frequency, "other")
    end
    key = Electrical::Motor.frame_sizes.keys.first
    refute I18n.exists?(Electrical::Motor.enum_translation_key(:frame_size, key))
    assert_equal key, Electrical::Motor.enum_label(:frame_size, key)
  end

  test "enum_search_options pairs each label with its stored value" do
    assert_equal [["Other", 0], ["50 Hz", 1], ["60 Hz", 2], ["400 Hz", 3]], Project.enum_search_options(:frequency)
  end

  test "enums are not ransortable, so ransack sorts them by label" do
    refute_includes Project.ransortable_attributes, "frequency"
    assert_includes Project.ransackable_attributes, "frequency"

    Project.delete_all
    %w[other hz50 hz60 hz400].each { |frequency| create(:project, frequency: frequency, discipline_codes: []) }
    # Label order ("400 Hz" < "50 Hz" < "60 Hz" < "Other"), not stored-value order.
    assert_equal %w[hz400 hz50 hz60 other], Project.ransack(s: "frequency asc").result.pluck(:frequency)
    assert_equal %w[other hz60 hz50 hz400], Project.ransack(s: "frequency desc").result.pluck(:frequency)
  end

  test "enum sort uses the labels of the current locale" do
    I18n.with_locale(:th) do
      sql = Project.ransack(s: "frequency asc").result.to_sql
      assert_includes sql, ActiveRecord::Base.connection.quote(I18n.t("activerecord.attributes.enums.frequency.other"))
    end
  end

  test "enum _eq filters on the stored value" do
    sql = Project.ransack(frequency_eq: Project.frequencies["hz60"]).result.to_sql
    assert_match(/"projects"\."frequency" = 2/, sql)
  end
end
