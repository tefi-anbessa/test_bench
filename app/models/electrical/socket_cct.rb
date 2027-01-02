module Electrical
  class SocketCct < Base

    # === Mixins ===
    include Tagable
    include Electrical::Demandable
    include Exportable

    # === Constants ===
    enum :socket_type, Constants.electrical.socket_cct.socket_type.to_h
    # Mirrors Electrical::SocketCctExtension#tagable_params - see
    # app/services/import/electrical/socket_ccts.rb.
    IMPORTABLE_ATTRIBUTES = %i[socket_type quantity notes].freeze

    # === Gem macros ===

    # === Attributes ===

    # === Associations ===

    # === Scopes ===

    # === Validations ===
    validates :socket_type, presence: true
    validates :quantity, numericality: { only_integer: true, greater_than: 0 }

    # === Callbacks ===

    # === Class methods ===

    # === Public methods ===

    # Columns a spreadsheet export can be grouped by - see
    # Exportable.export_group_by_keys.
    def self.export_group_by_keys
      %w[location stage socket_type]
    end

    # Exportable's row shape for this record (see
    # app/models/concerns/exportable.rb).
    def export_row
      {
        "id" => id,
        "tag" => label,
        "location" => tag&.location&.label,
        "stage" => tag&.stage,
        "socket_type" => socket_type,
        "quantity" => quantity,
        "notes" => notes,
      }
    end

    # === Private methods ===
    private

      def self.ransackable_attributes(auth_object = nil)
        ["socket_type", "quantity", "notes", "created_at", "updated_at"]
      end

      def self.ransackable_associations(auth_object = nil)
        [ "electrical_demand", "tag", "tag_discipline", "tag_discipline_project" ]
      end
  end
end