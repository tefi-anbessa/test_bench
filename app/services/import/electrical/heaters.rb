# app/services/import/electrical/heaters.rb
module Import
  module Electrical
    # Electrical::Heater plugin for the import framework - see
    # Import::TagableBase for what's generic to every tagable importer.
    # Resolved by Import::Base.registered("electrical/heaters") via naming
    # convention.
    class Heaters < TagableBase
      def model_class
        ::Electrical::Heater
      end

      def permitted_attributes
        ::Electrical::Heater::IMPORTABLE_ATTRIBUTES
      end

      def own_column_definitions
        [
          # heater_type/application/sheath_material/insulation_material are
          # all enums with plain lowercase_with_underscore keys (see
          # Electrical::Heater) - normalizing case/spacing lets a real
          # spreadsheet's wording still match (see
          # Import::Electrical::Motors for the same pattern).
          ColumnDefinition.new(key: :heater_type, label: "Heater Type", required: true,
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :application, label: "Application", required: true,
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :sheath_material, label: "Sheath Material",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :insulation_material, label: "Insulation Material",
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :ingress_protection, label: "Ingress Protection", aliases: ["IP Rating", "IP"]),
          ColumnDefinition.new(key: :sheath_temperature_max, label: "Sheath Temperature Max",
            coercer: ->(value) { value.to_s.strip.presence&.to_f }),
          ColumnDefinition.new(key: :power_density_min, label: "Power Density Min",
            coercer: ->(value) { value.to_s.strip.presence&.to_f }),
          ColumnDefinition.new(key: :power_density_max, label: "Power Density Max",
            coercer: ->(value) { value.to_s.strip.presence&.to_f }),
          ColumnDefinition.new(key: :notes, label: "Notes")
        ]
      end
    end
  end
end
