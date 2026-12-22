# app/services/import/instrument/pressure_gauges.rb
module Import
  module Instrument
    # Instrument::PressureGauge plugin for the import framework - see
    # Import::TagableBase for what's generic to every tagable importer.
    # Resolved by Import::Base.registered("instrument/pressure_gauges") via
    # naming convention.
    class PressureGauges < TagableBase
      def model_class
        ::Instrument::PressureGauge
      end

      def permitted_attributes
        ::Instrument::PressureGauge::IMPORTABLE_ATTRIBUTES
      end

      def own_column_definitions
        [
          # Every enum field here has plain lowercase_with_underscore keys
          # (see Instrument::PressureGauge) - normalizing case/spacing means
          # "Positive Pressure" from a real spreadsheet still matches the
          # enum key, rather than failing record validation with a raw
          # ArgumentError. Mirrors Import::Electrical::Motors' own
          # motor_type coercer.
          ColumnDefinition.new(key: :measurement_type, label: "Measurement Type", required: true,
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :pressure_unit, label: "Pressure Unit",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :range_min, label: "Range Min", required: true,
            coercer: ->(value) { value.to_s.strip.presence&.to_f }),
          ColumnDefinition.new(key: :range_max, label: "Range Max", required: true,
            coercer: ->(value) { value.to_s.strip.presence&.to_f }),
          ColumnDefinition.new(key: :fluid_phase, label: "Fluid Phase",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :process_fluid, label: "Process Fluid",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :accuracy_class, label: "Accuracy Class",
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
          ColumnDefinition.new(key: :movement_type, label: "Movement Type",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          # Blank cell stays nil (unknown), not false - only a non-blank
          # cell is cast to a real boolean.
          ColumnDefinition.new(key: :liquid_filled, label: "Liquid Filled",
            coercer: ->(value) { value.to_s.strip.presence && ActiveModel::Type::Boolean.new.cast(value.to_s.strip) }),
          ColumnDefinition.new(key: :fill_fluid, label: "Fill Fluid",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :ingress_protection, label: "Ingress Protection", aliases: ["IP Rating", "IP"]),
          ColumnDefinition.new(key: :safety_pattern, label: "Safety Pattern",
            coercer: ->(value) { value.to_s.strip.presence && ActiveModel::Type::Boolean.new.cast(value.to_s.strip) }),
          ColumnDefinition.new(key: :notes, label: "Notes")
        ]
      end
    end
  end
end
