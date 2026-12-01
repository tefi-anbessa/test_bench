class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  def next(attribute = :id)
    self.class.where("#{self.class.table_name}.#{attribute} > ?", self.send(attribute)).order("#{self.class.table_name}.#{attribute} ASC").first || self
  end

  def prev(attribute = :id)
    self.class.where("#{self.class.table_name}.#{attribute} < ?", self.send(attribute)).order("#{self.class.table_name}.#{attribute} DESC").first || self
  end
  
  # The i18n key for an enum value's translation - the model's own key if
  # it has one, else the shared key under activerecord.attributes.enums
  # (see config/constants/core.yml's enums: block). Shared with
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

  def self.nilifies_blank(*attrs)
    before_validation do
      attrs.each do |attr|
        self[attr] = nil if self[attr].blank?
      end
    end
  end

end
