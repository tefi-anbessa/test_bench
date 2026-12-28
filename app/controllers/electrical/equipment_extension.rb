# frozen_string_literal: true
module Electrical
  module EquipmentExtension

    private

      def setup_additional_form_data
        # Add any model specific form data here.
      end

      def after_create_hook(equipment)
        # Add any model specific after create hook logic here.
      end

      def after_update_hook(equipment)
        # Add any model specific after update hook logic here.
      end

      # Only allow a list of trusted parameters through.
      def tagable_params
        params.require(:electrical_equipment)
        .permit(:equipment_type, :ingress_protection, :additional_data, :notes)
      end
  end
end
