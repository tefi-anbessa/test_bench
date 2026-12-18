module ChangeManagement
  class Base < ApplicationRecord
    self.abstract_class = true

    # Default discipline for tagable models to reference back to this module, used in testing. 
    # Not used in the application, as projects can set their own disciplines.
    # def self.discipline
    #   'Change'
    # end

    def self.swatch
      Swatch.find_by(name: "app_theme")
    end
  end
end