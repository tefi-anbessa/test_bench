module Electrical
  class Heater < Base

    # === Mixins ===
    include Tagable
    include Electrical::Demandable
    include Exportable
    include IngressProtected

    # === Constants ===
    # enum declarations
    enum :heater_type, Constants.electrical.heater.heater_type.to_h
    enum :application, Constants.electrical.heater.application.to_h
    enum :sheath_material, Constants.electrical.heater.sheath_material.to_h, prefix: true
    enum :insulation_material, Constants.electrical.heater.insulation_material.to_h, prefix: true
    # Mirrors Electrical::HeaterExtension#tagable_params - see
    # app/services/import/electrical/heaters.rb.
    IMPORTABLE_ATTRIBUTES = %i[heater_type application ingress_protection sheath_temperature_max
      power_density_min power_density_max sheath_material insulation_material notes].freeze

    # === Gem macros ===

    # === Attributes ===

    # === Associations ===

    # === Scopes ===

    # === Validations ===    
    # Presence validation for required fields.
    validates :heater_type, presence: true
    validates :application, presence: true

    # === Callbacks ===

    # === Class methods ===

    # === Public methods ===

    # Columns a spreadsheet export can be grouped by - see
    # Exportable.export_group_by_keys.
    def self.export_group_by_keys
      %w[location stage heater_type]
    end

    # Exportable's row shape for this record (see
    # app/models/concerns/exportable.rb).
    def export_row
      {
        "id" => id,
        "tag" => label,
        "location" => tag&.location&.label,
        "stage" => tag&.stage,
        "heater_type" => heater_type,
        "application" => application,
        "ingress_protection" => ingress_protection,
        "sheath_temperature_max" => sheath_temperature_max,
        "power_density_min" => power_density_min,
        "power_density_max" => power_density_max,
        "sheath_material" => sheath_material,
        "insulation_material" => insulation_material,
        "notes" => notes,
      }
    end

    # === Private methods ===
    private

    def self.ransackable_attributes(auth_object = nil)
      ["heater_type", "application", "ingress_protection", "sheath_temperature_max", "power_density_min",
        "power_density_max", "sheath_material", "insulation_material", "created_at", "updated_at"]
    end

    def self.ransackable_associations(auth_object = nil)
      [ "tag", "tag_discipline", "tag_discipline_project" ]
    end
  end
end