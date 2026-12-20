module Electrical 
  class Base < ApplicationRecord
    self.abstract_class = true
    # Add shared module behavior here
    # Default accredited user role with content creation permissions
    def self.required_role
      :designer
    end

    # Default discipline for tagable models to reference back to this module, used in testing. 
    # Not used in the application, as projects can set their own disciplines.
    def self.discipline
      "Electrical"
    end

    def self.swatch
      Swatch.find_by(name: "Electrical") || Swatch.find_by(name: "app_theme")
    end
  end
end
