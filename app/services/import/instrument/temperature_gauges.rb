# app/services/import/instrument/temperature_gauges.rb
module Import
  module Instrument
    # Instrument::TemperatureGauge plugin for the import framework - see
    # Import::TagableBase for what's generic to every tagable importer.
    # Resolved by Import::Base.registered("instrument/temperature_gauges")
    # via naming convention.
    class TemperatureGauges < TagableBase
      def model_class
        ::Instrument::TemperatureGauge
      end

      def permitted_attributes
        ::Instrument::TemperatureGauge::IMPORTABLE_ATTRIBUTES
      end

      def own_column_definitions
        [
          # Every enum field here has plain lowercase_with_underscore keys
          # (see Instrument::TemperatureGauge) - normalizing case/spacing
          # means "Bimetallic" or "bimetallic " from a real spreadsheet
          # still matches the enum key. Mirrors Import::Electrical::Motors'
          # own motor_type coercer.
          ColumnDefinition.new(key: :sensor_type, label: "Sensor Type", required: true,
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :temperature_unit, label: "Temperature Unit",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :range_min, label: "Range Min", required: true,
            coercer: ->(value) { value.to_s.strip.presence&.to_f }),
          ColumnDefinition.new(key: :range_max, label: "Range Max", required: true,
            coercer: ->(value) { value.to_s.strip.presence&.to_f }),
          ColumnDefinition.new(key: :stem_length, label: "Stem Length",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :stem_type, label: "Stem Type",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :dial_size, label: "Dial Size",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :connection_type, label: "Connection Type",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :connection_size, label: "Connection Size",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :case_material, label: "Case Material",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :wetted_material, label: "Wetted Material",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :ingress_protection, label: "Ingress Protection", aliases: ["IP Rating", "IP"]),
          ColumnDefinition.new(key: :notes, label: "Notes")
        ]
      end
    end
  end
end
