# frozen_string_literal: true
module Electrical
  class Equipment < Base
  # === Mixins ===
    include Tagable
    include Electrical::Demandable
    include Exportable
    include IngressProtected

  # === Constants ===
    # enum declarations

  # === Gem macros ===

  # === Attributes ===

  # === Associations ===

  # === Scopes ===

  # === Validations ===
    # Presence validation for required fields.
    validates :equipment_type, presence: true

    # Uniqueness validation for unique fields.

  # === Callbacks ===

  # === Class methods ===

  # === Class methods - Queries ===

  # === Public methods ===

    # Columns a spreadsheet export can be grouped by - see
    # Exportable.export_group_by_keys.
    def self.export_group_by_keys
      %w[location stage]
    end

    # Exportable's row shape for this record
    def export_row
      {
        "id" => id,
        "tag" => label,
        "location" => tag&.location&.label,
        "stage" => tag&.stage,
        "equipment_type" => equipment_type,
        "ingress_protection" => ingress_protection,
        "additional_data" => additional_data,
        "notes" => notes,
      }
    end

  # === Private methods ===
    private

    def self.ransackable_attributes(auth_object = nil)
      ["equipment_type", "ingress_protection", "additional_data", "notes", "created_at", "updated_at"]
    end

    def self.ransackable_associations(auth_object = nil)
      ["tag", "tag_discipline", "tag_discipline_project"]
    end
  end
end
