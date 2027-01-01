module Instrument
  class Base < ApplicationRecord
    self.abstract_class = true
    # Add shared module behavior here
    
    def self.required_role
      :designer
    end

    def self.swatch
      Swatch.find_by(name: "Instrument") || Swatch.find_by(name: "app_theme")
    end
  end
end