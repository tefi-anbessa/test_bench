# frozen_string_literal: true
class Location < ApplicationRecord
  # === Mixins ===

  # === Constants ===
    # Fixed single nesting - see NestedResourcesController#nesting.
    NESTED_SCOPES = %i[project].freeze
    # enum declarations
    enum :exposure, Constants.location.exposure.to_h, prefix: true
    enum :corrosivity, Constants.location.corrosivity.to_h, prefix: true

  # === Gem macros ===
    has_paper_trail

  # === Attributes ===

  # === Associations ===
    belongs_to :project

  # === Scopes ===

  # === Validations ===
    # Presence validation for required fields.
    validates :name, presence: true
    
    # Uniqueness validation for unique fields.
    validates :name, uniqueness: { scope: :project_id }

  # === Callbacks ===

  # === Class methods ===

  # === Class methods - Queries ===
    # Provide SQL for ordering records in the navigator
    def self.navigator_order_sql
      "locations.created_at ASC"
    end

  # === Public methods ===
    def label
      name
    end

    def long_label
      "#{project.code} - #{name}"
    end
    
  # === Private methods ===
    private

    def self.ransackable_attributes(auth_object = nil)
      [:name, :description, :exposure, :exposure_notes, :corrosivity, :corrosivity_notes,
        :created_at, :updated_at]
    end

    def self.ransackable_associations(auth_object = nil)
      [:project]
    end
end