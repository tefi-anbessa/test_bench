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
    "activerecord.attributes.enums.#{enum_name.to_s.pluralize}.#{enum_value}"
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
