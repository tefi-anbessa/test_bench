# frozen_string_literal: true
module Instrument
  class PressureGauge < Base
  # === Mixins ===
    include Tagable
    include Exportable
    include IngressProtected

  # === Constants ===
    # See app/services/import/instrument/pressure_gauges.rb#permitted_attributes
    # - :accessories is deliberately excluded (jsonb, not expressible as a
    # flat CSV cell).
    IMPORTABLE_ATTRIBUTES = %i[
      measurement_type pressure_unit range_min range_max fluid_phase process_fluid
      accuracy_class dial_size connection_type connection_size case_material
      wetted_material movement_type liquid_filled fill_fluid ingress_protection
      safety_pattern notes
    ].freeze

    # enum declarations
    enum :measurement_type, Constants.shared_enums.measurement_type.to_h, prefix: true
    enum :pressure_unit, Constants.shared_enums.pressure_unit.to_h, prefix: true
    enum :fluid_phase, Constants.shared_enums.fluid_phase.to_h, prefix: true
    enum :process_fluid, Constants.shared_enums.process_fluid.to_h, prefix: true
    enum :accuracy_class, Constants.shared_enums.accuracy_class.to_h, prefix: true
    enum :dial_size, Constants.shared_enums.dial_size.to_h, prefix: true
    enum :connection_type, Constants.shared_enums.connection_type.to_h, prefix: true
    enum :connection_size, Constants.shared_enums.connection_size.to_h, prefix: true
    enum :case_material, Constants.shared_enums.case_material.to_h, prefix: true
    enum :wetted_material, Constants.shared_enums.wetted_material.to_h, prefix: true
    enum :movement_type, Constants.shared_enums.movement_type.to_h, prefix: true
    enum :fill_fluid, Constants.shared_enums.fill_fluid.to_h, prefix: true

  # === Gem macros ===

  # === Attributes ===

  # === Associations ===

  # === Scopes ===

  # === Validations ===
    # Presence validation for required fields.
    validates :measurement_type, presence: true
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
    %w[location stage measurement_type]
  end

  # Exportable's row shape for this record (see
  # app/models/concerns/exportable.rb).
  def export_row
    {
      "id" => id,
      "tag" => label,
      "location" => tag&.location&.label,
      "stage" => tag&.stage,
      "measurement_type" => measurement_type,
      "pressure_unit" => pressure_unit,
      "range_min" => range_min,
      "range_max" => range_max,
      "fluid_phase" => fluid_phase,
      "process_fluid" => process_fluid,
      "accuracy_class" => accuracy_class,
      "dial_size" => dial_size,
      "connection_type" => connection_type,
      "connection_size" => connection_size,
      "case_material" => case_material,
      "wetted_material" => wetted_material,
      "movement_type" => movement_type,
      "liquid_filled" => liquid_filled,
      "fill_fluid" => fill_fluid,
      "ingress_protection" => ingress_protection,
      "safety_pattern" => safety_pattern,
      "accessories" => accessories,
      "notes" => notes,
    }
  end

  # === Private methods ===
    private

    def self.ransackable_attributes(auth_object = nil)
      ["measurement_type", "pressure_unit", "fluid_phase", "process_fluid", "accuracy_class", "dial_size", "connection_type", "connection_size", "case_material", "wetted_material", "movement_type", "fill_fluid", "ingress_protection", "accessories", "notes", "created_at", "updated_at"]
    end

    def self.ransackable_associations(auth_object = nil)
      ["tag", "tag_discipline", "tag_discipline_project"]
    end
  end
end