# app/services/import/electrical/light_ccts.rb
module Import
  module Electrical
    # Electrical::LightCct plugin for the import framework - see
    # Import::TagableBase for what's generic to every tagable importer.
    # Resolved by Import::Base.registered("electrical/light_ccts") via
    # naming convention.
    class LightCcts < TagableBase
      def model_class
        ::Electrical::LightCct
      end

      def permitted_attributes
        ::Electrical::LightCct::IMPORTABLE_ATTRIBUTES
      end

      def own_column_definitions
        [
          # light_fitting_type's enum keys are plain lowercase words (see
          # Electrical::LightCct) - safe to normalize case/spacing, same
          # pattern as Import::Electrical::Motors.
          ColumnDefinition.new(key: :light_fitting_type, label: "Light Fitting Type", required: true,
            coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
          ColumnDefinition.new(key: :quantity, label: "Quantity", required: true,
            coercer: ->(value) { value.to_s.strip.presence&.to_i }),
          ColumnDefinition.new(key: :notes, label: "Notes")
        ]
      end
    end
  end
end
