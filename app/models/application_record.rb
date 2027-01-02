class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class
  include JsonbTextInput

  def next(attribute = :id)
    self.class.where("#{self.class.table_name}.#{attribute} > ?", self.send(attribute)).order("#{self.class.table_name}.#{attribute} ASC").first || self
  end

  def prev(attribute = :id)
    self.class.where("#{self.class.table_name}.#{attribute} < ?", self.send(attribute)).order("#{self.class.table_name}.#{attribute} DESC").first || self
  end
  
  # The i18n key for an enum value's translation - the model's own key if
  # it has one, else the shared key under activerecord.attributes.enums
  # (see config/constants/shared_enums.yml). Shared with
  # ModelTestMacros#test_enum_translations so both resolve the same way.
  def self.enum_translation_key(enum_name, enum_value)
    specific = "activerecord.attributes.#{model_name.i18n_key}.#{enum_name.to_s.pluralize}.#{enum_value}"
    return specific if I18n.exists?(specific)
    # Singular, not pluralized like the model-specific key above - that
    # pluralization exists only to disambiguate an enum's options from the
    # field's own label, translated as a sibling under the same model key.
    # Nothing shares a key with an enum's own name under enums:, so there's
    # nothing to disambiguate from - the key here is just the enum's name.
    "activerecord.attributes.enums.#{enum_name}.#{enum_value}"
  end

  def self.human_enum_name(enum_name, enum_value)
    return "" if enum_value.nil?
    I18n.t(enum_translation_key(enum_name, enum_value))
  end

  # The text shown for an enum value: its translation where one exists
  # (:enum_translated), otherwise the key itself (:enum).
  def self.enum_label(enum_name, enum_value)
    key = enum_translation_key(enum_name, enum_value)
    I18n.exists?(key) ? I18n.t(key) : enum_value.to_s
  end

  # [label, stored value] pairs for an enum, for search selectors - ransack
  # casts an _eq value with the column type, so the value must be the
  # stored integer, not the enum key.
  def self.enum_search_options(enum_name)
    defined_enums.fetch(enum_name.to_s).map { |key, value| [enum_label(enum_name, key), value] }
  end

  # Every enum sorts by its label in the current locale rather than its
  # stored integer. Ransack falls back to a sort_by_<attr>_<dir> scope for
  # any attribute that isn't ransortable, so enums are removed from
  # ransortable_attributes and given those scopes. Filtering (_eq) still
  # uses the stored value.
  def self.enum(name = nil, values = nil, **options)
    super.tap { define_label_sort_scopes(name) { label_sort_sql(name) } if name }
  end

  def self.ransortable_attributes(auth_object = nil)
    super - defined_enums.keys
  end

  # Defines sort_by_<name>_asc/desc scopes ordering by the SQL the block
  # returns - the block runs per query, so the current locale applies.
  def self.define_label_sort_scopes(name, &sql)
    %w[asc desc].each do |dir|
      scope :"sort_by_#{name}_#{dir}", -> { order(Arel.sql("#{sql.call} #{dir.upcase}")) }
    end
  end

  def self.label_sort_sql(enum_name)
    column = "#{connection.quote_table_name(table_name)}.#{connection.quote_column_name(enum_name)}"
    cases = defined_enums.fetch(enum_name.to_s).map do |key, value|
      "WHEN #{connection.quote(value)} THEN #{connection.quote(enum_label(enum_name, key))}"
    end
    "CASE #{column} #{cases.join(' ')} END"
  end

  def self.nilifies_blank(*attrs)
    before_validation do
      attrs.each do |attr|
        self[attr] = nil if self[attr].blank?
      end
    end
  end

end
