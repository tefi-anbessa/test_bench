# app/services/import/column_definition.rb
module Import
  # One importable field an Import::Base subclass declares via
  # #column_definitions - e.g. Tag's "prefix" column. Purely descriptive: it
  # knows how to recognize a sheet's header as this field and how to coerce a
  # raw cell value, but resolving foreign keys or building the target record
  # is the importer's own job, not this class's.
  class ColumnDefinition
    attr_reader :key, :label, :aliases, :required, :attribute

    # attribute: the export row key whose heading (in any locale) is also
    # this column's heading - the heading a spreadsheet export writes (see
    # Export::Spreadsheet and Exportable.export_heading). The key itself
    # unless the export's key differs (e.g. a tagable's full_tag column is
    # exported as tag).
    def initialize(key:, label:, aliases: [], required: false, coercer: ->(value) { value }, attribute: key)
      @key = key.to_sym
      @attribute = attribute.to_sym
      @label = label
      @aliases = Array(aliases).map { |a| normalize(a) }
      @required = required
      @coercer = coercer
    end

    def required?
      @required
    end

    # Does this sheet header plausibly mean this column? Matches on the
    # label, any declared alias, the raw key itself, or - given the
    # importer's model_class - the attribute's translated name in any
    # locale, so a file exported by this app matches in whichever
    # language it was exported.
    def matches?(header, model_class: nil)
      candidates = [normalize(label), normalize(key)] + aliases
      candidates += translated_names(model_class) if model_class
      candidates.include?(normalize(header))
    end

    def coerce(raw_value)
      return nil if raw_value.nil?
      @coercer.call(raw_value)
    end

    private

    def translated_names(model_class)
      I18n.available_locales.map do |locale|
        heading = if model_class.respond_to?(:export_heading)
          model_class.export_heading(attribute, locale: locale)
        else
          model_class.human_attribute_name(attribute, locale: locale)
        end
        normalize(heading)
      end
    end

    def normalize(text)
      text.to_s.strip.downcase.gsub(/[\s_-]+/, " ")
    end
  end
end
