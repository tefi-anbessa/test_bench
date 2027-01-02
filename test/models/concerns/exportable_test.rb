# frozen_string_literal: true
require "test_helper"

# Every Exportable model's export headings (see Export::Spreadsheet, which
# heads each column with the model's translated attribute name) have a
# translation key in every locale - the same keys human_attribute_name
# looks up, including a base class's.
class ExportableTest < ActiveSupport::TestCase
  Constants.exportable.each do |class_name|
    test "#{class_name} export headings have a translation in every locale" do
      model = class_name.constantize
      keys = create(model.model_name.singular).export_row.keys - ["id"]
      missing = I18n.available_locales.flat_map do |locale|
        keys.reject { |key| heading_key?(model, key, locale) }.map { |key| "#{locale}: #{key}" }
      end
      assert_empty missing, "#{class_name} export headings without a translation"
    end
  end

  private

    # A polymorphic association's type column is headed by the
    # association's own name (see Exportable.export_heading).
    def heading_key?(model, key, locale)
      key = key.delete_suffix("_type") if model.export_polymorphic_type_key?(key)
      model.lookup_ancestors.any? do |klass|
        I18n.exists?("activerecord.attributes.#{klass.model_name.i18n_key}.#{key}", locale)
      end || I18n.exists?("attributes.#{key}", locale)
    end
end
