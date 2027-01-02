# frozen_string_literal: true
module Instrument
  class TemperatureGauge < Base
  # === Mixins ===
    include Tagable
    include Exportable
    include IngressProtected

  # === Constants ===
    # See app/services/import/instrument/temperature_gauges.rb#permitted_attributes
    # - :accessories is deliberately excluded (jsonb, not expressible as a
    # flat CSV cell).
    IMPORTABLE_ATTRIBUTES = %i[
      sensor_type temperature_unit range_min range_max stem_length stem_type
      dial_size connection_type connection_size case_material wetted_material
      ingress_protection notes
    ].freeze

    # enum declarations
    enum :sensor_type, Constants.shared_enums.sensor_type.to_h, prefix: true
    enum :temperature_unit, Constants.shared_enums.temperature_unit.to_h, prefix: true
    enum :stem_length, Constants.instrument.temperature_gauge.stem_length.to_h, prefix: true
    enum :stem_type, Constants.instrument.temperature_gauge.stem_type.to_h, prefix: true
    enum :dial_size, Constants.shared_enums.dial_size.to_h, prefix: true
    enum :connection_type, Constants.shared_enums.connection_type.to_h, prefix: true
    enum :connection_size, Constants.shared_enums.connection_size.to_h, prefix: true
    enum :case_material, Constants.shared_enums.case_material.to_h, prefix: true
    enum :wetted_material, Constants.shared_enums.wetted_material.to_h, prefix: true

  # === Gem macros ===

  # === Attributes ===

  # === Associations ===

  # === Scopes ===

  # === Validations ===
    # Presence validation for required fields.
    validates :sensor_type, presence: true
    validates :range_min, presence: true
    validates :range_max, presence: true

    # Uniqueness validation for unique fields.

  # === Callbacks ===

  # === Class methods ===

  # === Class methods - Queries ===

  # === Public methods ===

    # Columns a spreadsheet export can be grouped by - see
    # Exportable.export_group_by_keys.
    def self.export_group_by_keys
      %w[location stage sensor_type]
    end

    # Exportable's row shape for this record (see
    # app/models/concerns/exportable.rb). No #export_scope override - every
    # tagable model reaches its discipline through its own #tag, which is
    # what Exportable's default already assumes.
    def export_row
      {
        "id" => id,
        "tag" => label,
        "location" => tag&.location&.label,
        "stage" => tag&.stage,
        "sensor_type" => sensor_type,
        "temperature_unit" => temperature_unit,
        "range_min" => range_min,
        "range_max" => range_max,
        "stem_length" => stem_length,
        "stem_type" => stem_type,
        "dial_size" => dial_size,
        "connection_type" => connection_type,
        "connection_size" => connection_size,
        "case_material" => case_material,
        "wetted_material" => wetted_material,
        "ingress_protection" => ingress_protection,
        "accessories" => accessories,
        "notes" => notes,
      }
    end

  # === Private methods ===
    private

    def self.ransackable_attributes(auth_object = nil)
      ["sensor_type", "temperature_unit", "stem_length", "stem_type", "dial_size", 
        "connection_type", "connection_size", "case_material", "wetted_material", 
        "ingress_protection", "accessories", "notes", "created_at", "updated_at"]
    end

    def self.ransackable_associations(auth_object = nil)
      ["tag", "tag_discipline", "tag_discipline_project"]
    end
  end
end
