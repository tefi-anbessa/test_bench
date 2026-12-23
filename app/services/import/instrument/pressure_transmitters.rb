# app/services/import/instrument/pressure_transmitters.rb
module Import
  module Instrument
    # Instrument::PressureTransmitter plugin for the import framework - see
    # Import::TagableBase for what's generic to every tagable importer.
    # Resolved by Import::Base.registered("instrument/pressure_transmitters")
    # via naming convention.
    class PressureTransmitters < TagableBase
      def model_class
        ::Instrument::PressureTransmitter
      end

      def permitted_attributes
        ::Instrument::PressureTransmitter::IMPORTABLE_ATTRIBUTES
      end

      def own_column_definitions
        [
          # Every enum field here has plain lowercase_with_underscore keys
          # (see Instrument::PressureTransmitter) - normalizing case/
          # spacing means "4-20 mA" or similar spreadsheet casing still
          # matches the enum key. Mirrors Import::Electrical::Motors' own
          # motor_type coercer.
          ColumnDefinition.new(key: :measurement_type, label: "Measurement Type", required: true,
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :pressure_unit, label: "Pressure Unit",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :range_min, label: "Range Min", required: true,
            coercer: ->(value) { value.to_s.strip.presence&.to_f }),
          ColumnDefinition.new(key: :range_max, label: "Range Max", required: true,
            coercer: ->(value) { value.to_s.strip.presence&.to_f }),
          ColumnDefinition.new(key: :signal, label: "Signal",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :communication, label: "Communication",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :fluid_phase, label: "Fluid Phase",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :process_fluid, label: "Process Fluid",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :accuracy_class, label: "Accuracy Class",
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
          ColumnDefinition.new(key: :ingress_protection, label: "Ingress Protection", aliases: ["IP Rating", "IP"]),
          ColumnDefinition.new(key: :notes, label: "Notes")
        ]
      end
    end
  end
end
