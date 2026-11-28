# frozen_string_literal: true
  class LocationPolicy < ProjectResourcePolicy
    # Returns the resource record
    def location
      record
    end

    # Inherit Scope from ProjectResourcePolicy

    # Inherit all actions from ProjectResourcePolicy
  end
