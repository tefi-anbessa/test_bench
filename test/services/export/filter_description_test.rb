require "test_helper"

module Export
  class FilterDescriptionTest < ActiveSupport::TestCase
    test "no search params gives no lines" do
      assert_empty FilterDescription.new(Electrical::Motor, nil).lines
      assert_empty FilterDescription.new(Electrical::Motor, {}).lines
    end

    test "each condition reads as attribute, predicate and value, in the current locale" do
      I18n.with_locale(:km) do
        lines = FilterDescription.new(Electrical::Motor, { "notes_cont" => "pump" }).lines
        assert_equal ["#{Electrical::Motor.human_attribute_name(:notes)} #{I18n.t('exports.predicates.cont')} pump"], lines
      end
    end

    test "an enum search shows the enum's label, not its stored value" do
      stored = Electrical::Motor.motor_types["synchronous"]
      lines = FilterDescription.new(Electrical::Motor, { "motor_type_eq" => stored.to_s }).lines
      assert_equal ["#{Electrical::Motor.human_attribute_name(:motor_type)} #{I18n.t('exports.predicates.eq')} " \
        "#{Electrical::Motor.enum_label(:motor_type, 'synchronous')}"], lines
    end

    test "a search on an associated model's attribute names both" do
      lines = FilterDescription.new(Cable, { "cable_type_code_cont" => "XLPE" }).lines
      assert_equal ["#{CableType.model_name.human} #{CableType.human_attribute_name(:code)} " \
        "#{I18n.t('exports.predicates.cont')} XLPE"], lines
    end
  end
end
