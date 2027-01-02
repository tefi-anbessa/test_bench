# frozen_string_literal: true

class Cable < ApplicationRecord

  # === Mixins ===
  include Tagable
  include Exportable

  # === Constants ===
  # Doubles as Copyable.attributes_for_copy's whitelist (see
  # app/models/concerns/copyable.rb) and the base of Import::Cables'
  # permitted_attributes. from_id/from_type/to_id/to_type are polymorphic
  # references to a specific record, so they aren't listed - Copyable never
  # copies polymorphic columns, and Import::Cables adds them itself.
  IMPORTABLE_ATTRIBUTES = %i[
    cable_type_id route_length vertical_allowance termination_allowance
    start_mark end_mark notes
  ].freeze

  # === Gem macros ===

  # === Attributes ===
  # Transient, not a DB column - set by Electrical::CableExtension#tagable_params
  # (or any other discipline's own extension) before the record is first
  # validated. See #cable_type_matches_discipline below for why this is
  # necessary: on create, the owning Tag's belongs_to-autosave saves this
  # record *before* the Tag row's own tagable_id is written, so #discipline
  # (has_one, through: :tag, from the Tagable concern) can't resolve yet -
  # there is no Tag row pointing back at this not-yet-persisted id. The
  # controller already knows the discipline at that point (it's fixed by
  # the nested route), so it's passed in explicitly rather than guessed.
  # Not needed on update - by then the Tag is already persisted and
  # #discipline resolves normally.
  attr_accessor :creation_discipline

  # === Associations ===
  # CableType is a single shared class (its own discipline-specific remainder is 
  # handled via delegated_type, see app/models/cable_type.rb), so Cable only 
  # ever points at one class.
  belongs_to :cable_type

  belongs_to :from, polymorphic: true, optional: true
  belongs_to :to, polymorphic: true, optional: true

  # === Scopes ===

  # === Validations ===
  validate :cable_type_matches_discipline
  validate :validate_from_uniqueness
  validate :validate_to_uniqueness

  # === Callbacks ===

  # === Class methods ===
  def self.safe_connection_types
    Constants.electrical.connect_options.select{ |type| type.safe_constantize.present? }
  end

  # Whether this (now core) tagable type is available for a given
  # discipline - the hook Discipline#accepts_tagable_type? falls back to
  # for a type with no module of its own to match against. Available
  # wherever the discipline's own module defines a CableType detail class
  # (CableType itself is shared - what varies per discipline is only
  # whether it has a delegated detail subtype to attach).
  def self.discipline_available?(discipline)
    discipline.cable_type_detail_class.present?
  end

  # === Public methods ===

  # Columns a spreadsheet export can be grouped by - see
  # Exportable.export_group_by_keys.
  def self.export_group_by_keys
    %w[location stage]
  end

  # Export row keys holding a class name, written to a spreadsheet as the
  # class's translated model name - see Exportable.export_model_name_keys.
  def self.export_model_name_keys
    %w[from_type to_type]
  end

  # Exportable's row shape for this record (see
  # app/models/concerns/exportable.rb). #from/#to are polymorphic
  # (Electrical::Circuit or Electrical::Demand), so each is written as its
  # type plus its long label, which is unique within the project and is what
  # Import::Cables resolves the reference from.
  def export_row
    {
      "id" => id,
      "tag" => label,
      "location" => tag&.location&.label,
      "stage" => tag&.stage,
      "cable_type" => cable_type.label,
      "route_length" => route_length&.to_f,
      "vertical_allowance" => vertical_allowance&.to_f,
      "termination_allowance" => termination_allowance&.to_f,
      "start_mark" => start_mark,
      "end_mark" => end_mark,
      "from_type" => from_type,
      "from" => from&.long_label,
      "to_type" => to_type,
      "to" => to&.long_label,
      "notes" => notes,
    }
  end

  # === Private methods ===
  private

    # See the #creation_discipline comment above for why this can't just
    # read #discipline unconditionally - on create, it isn't resolvable yet.
    def cable_type_matches_discipline
      return if cable_type.blank?
      effective_discipline = creation_discipline || discipline
      return if effective_discipline.blank?
      return if cable_type.discipline == effective_discipline
      errors.add(:cable_type, I18n.t("activerecord.errors.models.cable.attributes.cable_type.discipline_mismatch"))
    end

    def validate_from_uniqueness
      return unless from_type.present? && from_id.present?
      if Cable.where(from_type: from_type, from_id: from_id).where.not(id: id).exists?
        errors.add(:from_id, :taken)
      end
    end

    def validate_to_uniqueness
      return unless to_type.present? && to_id.present?
      if Cable.where(to_type: to_type, to_id: to_id).where.not(id: id).exists?
        errors.add(:to_id, :taken)
      end
    end

    def self.ransackable_attributes(auth_object = nil)
      ["route_length", "vertical_allowance", "termination_allowance",
        "start_mark", "end_mark", "notes", "created_at", "updated_at",
        "from_full_tag", "to_full_tag"]
    end

    def self.ransackable_associations(auth_object = nil)
      ["tag", "tag_discipline", "tag_discipline_project", "cable_type", "from", "to"]
    end

    # #from/#to are polymorphic (Electrical::Circuit or Electrical::Demand
    # - see #safe_connection_types), and neither target has a tag one hop
    # away the way every other tagable does: a Circuit has none at all
    # (its identity is its switchboard's tag + circuit number - see
    # Electrical::Circuit#long_label), and a Demand borrows its tag from
    # its demandable (#tag is a derived lookup, not a real association -
    # see Electrical::Demand#tag). So sorting/searching by "the associated
    # full tag" needs a two-branch, two-hop correlated subquery, not a
    # normal Ransack association traversal - mirrors
    # Electrical::Demand#with_tags's own raw-SQL polymorphic join,
    # extended one hop further for each branch (via the circuit's
    # switchboard, or the demand's demandable).
    def self.full_tag_ransacker_sql(column_prefix)
      Arel.sql(<<~SQL.squish)
        CASE cables.#{column_prefix}_type
          WHEN 'Electrical::Circuit' THEN (
            SELECT tags.full_tag FROM electrical_circuits
            INNER JOIN electrical_switchboards ON electrical_switchboards.id = electrical_circuits.electrical_switchboard_id
            INNER JOIN tags ON tags.tagable_type = 'Electrical::Switchboard' AND tags.tagable_id = electrical_switchboards.id
            WHERE electrical_circuits.id = cables.#{column_prefix}_id
          )
          WHEN 'Electrical::Demand' THEN (
            SELECT tags.full_tag FROM electrical_demands
            INNER JOIN tags ON tags.tagable_type = electrical_demands.demandable_type AND tags.tagable_id = electrical_demands.demandable_id
            WHERE electrical_demands.id = cables.#{column_prefix}_id
          )
        END
      SQL
    end
    private_class_method :full_tag_ransacker_sql

    ransacker(:from_full_tag) { full_tag_ransacker_sql("from") }
    ransacker(:to_full_tag) { full_tag_ransacker_sql("to") }
end
