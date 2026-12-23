# frozen_string_literal: true
module Instrument
  module TemperatureGaugeExtension

    private

      def setup_additional_form_data
        # Add any model specific form data here.
      end

      def after_create_hook(temperature_gauge)
        # Add any model specific after create hook logic here.
      end

      def after_update_hook(temperature_gauge)
        # Add any model specific after update hook logic here.
      end

      # Only allow a list of trusted parameters through.
      def tagable_params
        params.require(:instrument_temperature_gauge)
        .permit(:sensor_type, :temperature_unit, :range_min, :range_max, 
                :stem_length, :stem_type, :dial_size, :connection_type, 
                :connection_size, :case_material, :wetted_material, 
                :ingress_protection, :accessories, :notes)
      end
  end
end
