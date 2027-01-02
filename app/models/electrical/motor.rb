module Electrical
  class Motor < Base

    # === Mixins ===
    include Tagable
    include Electrical::Demandable
    include Exportable
    include IngressProtected

    # === Constants ===
    enum :motor_type, Constants.electrical.motor.motor_type.to_h
    enum :frame_size, Constants.electrical.motor.frame_size.to_h
    # Mirrors Electrical::MotorExtension#tagable_params - see
    # app/services/import/electrical/motors.rb.
    IMPORTABLE_ATTRIBUTES = %i[motor_type frame_size poles ingress_protection speed_rated notes].freeze

    # === Gem macros ===

    # === Attributes ===

    # === Associations ===

    # === Scopes ===

    # === Validations ===
    validates :motor_type, presence: true

    # === Callbacks ===

    # === Class methods ===

    # === Public methods ===

    # Columns a spreadsheet export can be grouped by - see
    # Exportable.export_group_by_keys.
    def self.export_group_by_keys
      %w[location stage motor_type]
    end

    # Exportable's row shape for this record (see
    # app/models/concerns/exportable.rb).
    def export_row
      {
        "id" => id,
        "tag" => label,
        "location" => tag&.location&.label,
        "stage" => tag&.stage,
        "motor_type" => motor_type,
        "frame_size" => frame_size,
        "poles" => poles,
        "ingress_protection" => ingress_protection,
        "speed_rated" => speed_rated,
        "notes" => notes,
      }
    end

    # === Private methods ===
    private

      def self.ransackable_attributes(auth_object = nil)
        ["motor_type", "frame_size", "ingress_protection", "poles",
          "speed_rated", "notes", "created_at", "updated_at"]
      end

      def self.ransackable_associations(auth_object = nil)
        [ "electrical_demand", "tag", "tag_discipline", "tag_discipline_project" ]
      end
  end
end