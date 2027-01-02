module Electrical
  class Switchboard < Base

    # === Mixins ===
    include Tagable
    include Electrical::Demandable
    include Electrical::Distributable
    include Exportable
    include IngressProtected

    # === Constants ===
    enum :voltage_rating, Constants.cable.voltage_rating.to_h
    # Mirrors Electrical::SwitchboardExtension#tagable_params - see
    # app/services/import/electrical/switchboards.rb.
    IMPORTABLE_ATTRIBUTES = %i[ingress_protection voltage_rating busbar_rating busbar_fault_rating
      busbar_fault_duration cable_entry incomer_protection metering
      neutral_bar_connections earth_bar_connections notes].freeze

    # === Gem macros ===

    # === Attributes ===

    # === Associations ===    
    has_many :circuits, class_name: 'Electrical::Circuit', 
              foreign_key: 'electrical_switchboard_id', dependent: :destroy

    # === Scopes ===

    # === Validations ===
    validates :voltage_rating, presence: true
    validates :busbar_rating, presence: true

    # === Callbacks ===

    # === Class methods ===

    # === Public methods ===
    def downstream_connections
      circuits
    end

    # Columns a spreadsheet export can be grouped by - see
    # Exportable.export_group_by_keys.
    def self.export_group_by_keys
      %w[location stage voltage_rating]
    end

    # Exportable's row shape for this record (see
    # app/models/concerns/exportable.rb) - Switchboard is a plain Tagable
    # model, so unlike Electrical::Demand it needs no #export_scope
    # override at all. #circuit_count is the one field here with no
    # matching column - a plain column dump wouldn't have surfaced it.
    def export_row
      {
        "id" => id,
        "tag" => label,
        "location" => tag&.location&.label,
        "stage" => tag&.stage,
        "voltage_rating" => voltage_rating,
        "busbar_rating" => busbar_rating,
        "busbar_fault_rating" => busbar_fault_rating,
        "busbar_fault_duration" => busbar_fault_duration,
        "ingress_protection" => ingress_protection,
        "circuit_count" => circuits.count,
        "cable_entry" => cable_entry,
        "incomer_protection" => incomer_protection,
        "metering" => metering,
        "neutral_bar_connections" => neutral_bar_connections,
        "earth_bar_connections" => earth_bar_connections,
        "notes" => notes,
      }
    end

    # === Private methods ===
    private

      def self.ransackable_attributes(auth_object = nil)
        ["ingress_protection", "busbar_rating", "voltage_rating",
          "busbar_fault_rating", "busbar_fault_duration", "cable_entry",
          "incomer_protection", "metering", "neutral_bar_connections",
          "earth_bar_connections", "notes", "created_at", "updated_at"]
      end

      def self.ransackable_associations(auth_object = nil)
        [ "circuits", "tag", "tag_discipline", "tag_discipline_project", "electrical_demand" ]
      end

  end
end