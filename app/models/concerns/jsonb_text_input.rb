# frozen_string_literal: true

# A form submits a jsonb attribute as JSON text (see ViewHelper#form_field's
# :jsonb case), and ActiveRecord's jsonb type stores an assigned String as a
# JSON string, not as the object it describes. Before validation, every
# jsonb attribute holding a String is parsed: JSON text for an object or
# array becomes that object or array, and blank text becomes nil. Any other
# text - not JSON, or JSON for a bare string or number - is left as it is,
# so the form can show it again, and fails validation.
module JsonbTextInput
  extend ActiveSupport::Concern

  included do
    before_validation :parse_jsonb_text
    validate :jsonb_text_parsed
  end

  private

    def jsonb_attribute_names
      self.class.columns.select { |column| column.type == :jsonb }.map(&:name)
    end

    def parse_jsonb_text
      jsonb_attribute_names.each do |name|
        value = self[name]
        next unless value.is_a?(String)

        if value.blank?
          self[name] = nil
          next
        end

        parsed = begin
          JSON.parse(value)
        rescue JSON::ParserError
          nil
        end
        self[name] = parsed if parsed.is_a?(Hash) || parsed.is_a?(Array)
      end
    end

    def jsonb_text_parsed
      jsonb_attribute_names.each do |name|
        errors.add(name, :invalid) if self[name].is_a?(String) && !errors.added?(name, :invalid)
      end
    end
end
