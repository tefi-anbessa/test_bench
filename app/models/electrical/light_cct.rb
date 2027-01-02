module Electrical
  class LightCct < Base

    # === Mixins ===
    include Tagable
    include Electrical::Demandable
    include Exportable

    # === Constants ===
    enum :light_fitting_type, Constants.electrical.light_cct.light_fitting_type.to_h
    # Mirrors Electrical::LightCctExtension#tagable_params - see
    # app/services/import/electrical/light_ccts.rb.
    IMPORTABLE_ATTRIBUTES = %i[light_fitting_type quantity notes].freeze

    # === Gem macros ===

    # === Attributes ===

    # === Associations ===

    # === Scopes ===

    # === Validations ===
    validates :light_fitting_type, presence: true
    validates :quantity, numericality: { only_integer: true, greater_than: 0 }

    # === Callbacks ===

    # === Class methods ===

    # === Public methods ===

    # Columns a spreadsheet export can be grouped by - see
    # Exportable.export_group_by_keys.
    def self.export_group_by_keys
      %w[location stage light_fitting_type]
    end

    # Exportable's row shape for this record (see
    # app/models/concerns/exportable.rb).
    def export_row
      {
        "id" => id,
        "tag" => label,
        "location" => tag&.location&.label,
        "stage" => tag&.stage,
        "light_fitting_type" => light_fitting_type,
        "quantity" => quantity,
        "notes" => notes,
      }
    end

    # === Private methods ===
      
    # Validations

    private
      def self.ransackable_attributes(auth_object = nil)
        ["light_fitting_type", "quantity", "notes", "created_at", "updated_at"]
      end

      def self.ransackable_associations(auth_object = nil)
        [ "electrical_demand", "tag", "tag_discipline", "tag_discipline_project" ]
      end
  end
end