# frozen_string_literal: true
module Instrument
  class PressureTransmitter < Base
  # === Mixins ===
    include Tagable

  # === Constants ===
    # enum declarations
    enum :measurement_type, Constants.enums.measurement_type.to_h, prefix: true
    enum :pressure_unit, Constants.enums.pressure_unit.to_h, prefix: true
    enum :signal, Constants.enums.signal.to_h, prefix: true
    enum :communication, Constants.enums.communication.to_h, prefix: true
    enum :fluid_phase, Constants.enums.fluid_phase.to_h, prefix: true
    enum :process_fluid, Constants.enums.process_fluid.to_h, prefix: true
    enum :accuracy_class, Constants.enums.accuracy_class.to_h, prefix: true
    enum :connection_type, Constants.enums.connection_type.to_h, prefix: true
    enum :connection_size, Constants.enums.connection_size.to_h, prefix: true
    enum :case_material, Constants.enums.case_material.to_h, prefix: true
    enum :wetted_material, Constants.enums.wetted_material.to_h, prefix: true
    enum :movement_type, Constants.enums.movement_type.to_h, prefix: true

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

  # === Private methods ===
    private

    def self.ransackable_attributes(auth_object = nil)
      [:measurement_type, :pressure_unit, :signal, :communication, :fluid_phase, :process_fluid, :accuracy_class, :connection_type, :connection_size, :case_material, :wetted_material, :movement_type, :ingress_protection, :accessories, :notes, :created_at, :updated_at]
    end

    def self.ransackable_associations(auth_object = nil)
      [:tag, :tag_discipline, :tag_discipline_project]
    end
  end
end
