module Electrical
  class Circuit < Base
    # === Mixins ===
    include PaperTrailHistory
    include Exportable

    # === Constants ===
    enum :phase, Constants.electrical.phase_designation.to_h
    enum :device, Constants.electrical.protection.device.to_h
    enum :curve, Constants.electrical.protection.curve.to_h
    enum :elcb, Constants.electrical.protection.elcb.to_h

    # === Gem macros ===
    # Record all changes to this model's data
    has_paper_trail

    # === Attributes ===

    # === Associations ===
    belongs_to :switchboard, class_name: 'Electrical::Switchboard', foreign_key: :electrical_switchboard_id
    has_one :tag, through: :switchboard
    has_one :discipline, through: :switchboard
    has_one :project, through: :switchboard

    # A circuit has no tag of its own (it's numbered within its
    # switchboard, not individually tagged) - delegating full_tag to the
    # switchboard gives #export_row a stable grouping key (see
    # .claude/plans/export-engine.md): every circuit on the same
    # switchboard shares the same "tag", so a discipline-wide circuit
    # export can still be grouped per switchboard downstream.
    delegate :full_tag, to: :switchboard

    has_one :feeder, as: :from, class_name: 'Cable', dependent: :nullify
    has_one :demand, through: :feeder, source: :to, source_type: "Electrical::Demand"

    # === Scopes ===

    # === Validations ===
    # Validations
    validates :serial, numericality: { in: 1..36 }
    validates :serial, uniqueness: { scope: :switchboard }
    validates :poles, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 6 }, allow_nil: true

    # === Callbacks ===

    # === Class methods ===

    # === Class methods - Queries ===
    # Provide SQL for ordering documents in the navigator
    def self.navigator_order_sql
      <<~SQL.squish
        projects.code ASC,
        disciplines.sort_order ASC,
        tags.full_tag ASC,
        electrical_circuits.serial ASC
      SQL
    end

    # === Public methods ===
    def label
      return nil if serial.nil?
      format("#%02d", serial)
    end

    def long_label
      [switchboard.label, label].join(" ")
    end

    def next_serial
      Electrical::Circuit.where(electrical_switchboard_id: electrical_switchboard_id)
        .maximum(:serial)
        .to_i + 1
    end

    # Exportable's row shape for this record (see
    # app/models/concerns/exportable.rb). "tag" is the switchboard's own
    # full_tag, not a per-circuit identifier - see the #full_tag
    # delegation above.
    def export_row
      {
        "id" => id,
        "tag" => full_tag,
        "serial" => serial,
        "phase" => phase,
        "device" => device,
        "poles" => poles,
        "curve" => curve,
        "rating" => rating&.to_f,
        "elcb" => elcb,
        "contactor" => contactor,
        "notes" => notes,
      }
    end

    # === Private methods ===
    def self.ransackable_attributes(auth_object = nil)
      ["label", "long_label", "phase", "device", "poles", "curve", "rating", "elcb", "contactor",
        "notes", "created_at", "updated_at", "feeder_full_tag", "demand_full_tag"]
    end

    def self.ransackable_associations(auth_object = nil)
      [ "switchboard", "electrical_demand", "feeder" ]
    end

    # Ransacker for long_label method
    ransacker :long_label do |parent|
      parent.table.project(
        parent.table[:electrical_switchboard_id]
      )
    end

    # #feeder is a Cable (has_one, as: :from) - a real tagable, one hop
    # away via its own tag (see Tagable). #demand is one hop further
    # still: through the same feeder Cable's #to, to an Electrical::Demand,
    # which has no tag of its own and borrows one from its demandable
    # (see Electrical::Demand#tag) - the same indirection Cable's own
    # #from/#to ransackers resolve (see Cable.full_tag_ransacker_sql),
    # just approached from the circuit's end of the same feeder cable.
    ransacker :feeder_full_tag do
      Arel.sql(<<~SQL.squish)
        (
          SELECT tags.full_tag FROM cables
          INNER JOIN tags ON tags.tagable_type = 'Cable' AND tags.tagable_id = cables.id
          WHERE cables.from_type = 'Electrical::Circuit' AND cables.from_id = electrical_circuits.id
        )
      SQL
    end

    ransacker :demand_full_tag do
      Arel.sql(<<~SQL.squish)
        (
          SELECT tags.full_tag FROM cables
          INNER JOIN electrical_demands ON electrical_demands.id = cables.to_id AND cables.to_type = 'Electrical::Demand'
          INNER JOIN tags ON tags.tagable_type = electrical_demands.demandable_type AND tags.tagable_id = electrical_demands.demandable_id
          WHERE cables.from_type = 'Electrical::Circuit' AND cables.from_id = electrical_circuits.id
        )
      SQL
    end
  end
end