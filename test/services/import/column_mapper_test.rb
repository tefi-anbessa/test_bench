require "test_helper"

module Import
  class ColumnMapperTest < ActiveSupport::TestCase
    def definitions
      [
        ColumnDefinition.new(key: :full_tag, label: "Tag Number", required: true),
        ColumnDefinition.new(key: :discipline, label: "Discipline", aliases: ["Disc"]),
        ColumnDefinition.new(key: :service, label: "Service", required: true)
      ]
    end

    test "suggests a match for each header that fits a definition, and nil for one that doesn't" do
      mapper = ColumnMapper.new(definitions, headers: ["Tag Number", "Disc", "Notes"], model_class: Tag)
      assert_equal(
        { "Tag Number" => :full_tag, "Disc" => :discipline, "Notes" => nil },
        mapper.suggested_mapping
      )
    end

    test "a saved preset mapping wins over alias-matching" do
      mapper = ColumnMapper.new(
        definitions,
        headers: ["Tag Number", "Instrument Discipline"],
        model_class: Tag,
        preset_mapping: { "Instrument Discipline" => "discipline" }
      )
      assert_equal :discipline, mapper.suggested_mapping["Instrument Discipline"]
    end

    test "matches the model's translated attribute name in any locale, via the definition's attribute" do
      motor_definitions = [
        ColumnDefinition.new(key: :motor_type, label: "Motor Type"),
        ColumnDefinition.new(key: :full_tag, label: "Tag Number", attribute: :tag)
      ]
      headers = [::Electrical::Motor.human_attribute_name(:motor_type, locale: :km), ::Electrical::Motor.human_attribute_name(:tag, locale: :th)]
      mapper = ColumnMapper.new(motor_definitions, headers: headers, model_class: ::Electrical::Motor)
      assert_equal({ headers[0] => :motor_type, headers[1] => :full_tag }, mapper.suggested_mapping)
    end

    test "missing_required_keys lists required definitions nothing was mapped to" do
      mapper = ColumnMapper.new(definitions, headers: [], model_class: Tag)
      mapping = { "Tag Number" => :full_tag, "Notes" => nil }
      assert_equal [:service], mapper.missing_required_keys(mapping)
    end

    test "missing_required_keys is empty once every required definition is mapped" do
      mapper = ColumnMapper.new(definitions, headers: [], model_class: Tag)
      mapping = { "Tag Number" => :full_tag, "Service Column" => :service }
      assert_empty mapper.missing_required_keys(mapping)
    end
  end
end
