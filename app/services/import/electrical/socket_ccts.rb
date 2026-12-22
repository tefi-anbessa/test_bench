# app/services/import/electrical/socket_ccts.rb
module Import
  module Electrical
    # Electrical::SocketCct plugin for the import framework - see
    # Import::TagableBase for what's generic to every tagable importer.
    # Resolved by Import::Base.registered("electrical/socket_ccts") via
    # naming convention.
    class SocketCcts < TagableBase
      def model_class
        ::Electrical::SocketCct
      end

      def permitted_attributes
        ::Electrical::SocketCct::IMPORTABLE_ATTRIBUTES
      end

      def own_column_definitions
        [
          # socket_type's enum keys include embedded uppercase letters
          # (e.g. "10A", "10A_HVAC" - see Electrical::SocketCct) -
          # downcasing would break the match, so this stays a plain,
          # case-sensitive passthrough rather than Motor's normalizing
          # coercer.
          ColumnDefinition.new(key: :socket_type, label: "Socket Type", required: true,
            coercer: ->(value) { value.to_s.strip.presence }),
          ColumnDefinition.new(key: :quantity, label: "Quantity", required: true,
            coercer: ->(value) { value.to_s.strip.presence&.to_i }),
          ColumnDefinition.new(key: :notes, label: "Notes")
        ]
      end
    end
  end
end
