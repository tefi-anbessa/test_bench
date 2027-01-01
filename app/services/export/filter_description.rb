# app/services/export/filter_description.rb
module Export
  # An index's ransack search params as readable lines, one per condition
  # ("Motor Type equals Induction"), in the current locale - recorded on an
  # export's summary sheet so a filtered export says what it was filtered
  # by. Enum values show their labels, matching what the search form
  # showed.
  class FilterDescription
    def initialize(model_class, search_params)
      @model_class = model_class
      @search_params = search_params
    end

    def lines
      return [] if search_params.blank?
      model_class.ransack(search_params).conditions.map { |condition| describe(condition) }
    end

    private

    attr_reader :model_class, :search_params

    def describe(condition)
      attribute = condition.attributes.first
      values = condition.values.map { |value| value_label(attribute, value.value) }
      [attribute_label(attribute), I18n.t("exports.predicates.#{condition.predicate.name}"), values.join(", ")].join(" ")
    end

    def attribute_label(attribute)
      klass = attribute.klass
      return model_class.human_attribute_name(attribute.attr_name) if klass == model_class
      "#{klass.model_name.human} #{klass.human_attribute_name(attribute.attr_name)}"
    end

    # An enum search sends the stored integer.
    def value_label(attribute, value)
      klass = attribute.klass
      name = attribute.attr_name
      return value unless klass.defined_enums.key?(name)
      key = klass.defined_enums[name].key(value.to_i)
      key ? klass.enum_label(name, key) : value
    end
  end
end
