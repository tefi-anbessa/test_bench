# app/services/import/electrical/switchboards.rb
module Import
  module Electrical
    # Electrical::Switchboard plugin for the import framework - see
    # Import::TagableBase for what's generic to every tagable importer.
    # Resolved by Import::Base.registered("electrical/switchboards") via
    # naming convention.
    class Switchboards < TagableBase
      def model_class
        ::Electrical::Switchboard
      end

      def permitted_attributes
        ::Electrical::Switchboard::IMPORTABLE_ATTRIBUTES
      end

      def own_column_definitions
        [
          # voltage_rating reuses Constants.cable.voltage_rating, whose
          # keys embed "/" and uppercase units (e.g. "600/1000V",
          # "1.9/3.3kV") - downcasing would corrupt them, so this stays a
          # plain, case-sensitive passthrough rather than a normalizing
          # coercer.
          ColumnDefinition.new(key: :voltage_rating, label: "Voltage Rating", required: true,
            coercer: ->(value) { value.to_s.strip.presence }),
          ColumnDefinition.new(key: :busbar_rating, label: "Busbar Rating", required: true,
            coercer: ->(value) { value.to_s.strip.presence&.to_f }),
          ColumnDefinition.new(key: :busbar_fault_rating, label: "Busbar Fault Rating",
            coercer: ->(value) { value.to_s.strip.presence&.to_f }),
          ColumnDefinition.new(key: :busbar_fault_duration, label: "Busbar Fault Duration",
            coercer: ->(value) { value.to_s.strip.presence&.to_f }),
          ColumnDefinition.new(key: :cable_entry, label: "Cable Entry"),
          ColumnDefinition.new(key: :incomer_protection, label: "Incomer Protection"),
          ColumnDefinition.new(key: :metering, label: "Metering"),
          ColumnDefinition.new(key: :neutral_bar_connections, label: "Neutral Bar Connections"),
          ColumnDefinition.new(key: :earth_bar_connections, label: "Earth Bar Connections"),
          ColumnDefinition.new(key: :ingress_protection, label: "Ingress Protection", aliases: ["IP Rating", "IP"]),
          ColumnDefinition.new(key: :notes, label: "Notes")
        ]
      end
    end
  end
end
