module ProcessEngineering
  class Base < ApplicationRecord
    self.abstract_class = true
    # Add shared module behavior here

    # Default for every model in this module. A catalog-type model (e.g.
    # CableType) that needs a narrower role overrides this directly on
    # itself, the same way app/models/doc_type.rb does - not a second
    # method here.
    def self.required_role
      :designer
    end

    def label
      "define default label in app/models/process_engineering/base.rb"
    end

    def long_label
      "define default long_label in app/models/process_engineering/base.rb"
    end

    def self.swatch
      Swatch.find_by(name: "ProcessEngineering") || Swatch.find_by(name: "app_theme")
    end
  end
end