# frozen_string_literal: true

# Lets any model hand its own records over for revision-controlled
# export (see .claude/plans/export-engine.md) without the exporting code
# (DataSnapshot.export_content) needing to know anything model-specific.
# A model opts in by including this and implementing #export_row; most
# tagable models and their associated models (e.g. Electrical::Demand)
# are expected candidates over time, not just the one wired up so far.
module Exportable
  extend ActiveSupport::Concern

  class_methods do
    # Every record of this model belonging to the given discipline. Default
    # assumes a #discipline association reachable by a plain #joins - true
    # of every Tagable model (has_one :discipline, through: :tag). Override
    # where that doesn't hold (e.g. Electrical::Demand, which only reaches
    # discipline through its demandable's tag, not its own).
    def export_scope(discipline)
      joins(:discipline).where(disciplines: { id: discipline.id })
    end

    # The #export_row keys a spreadsheet export can be grouped by, one
    # sheet per value (see Export::Spreadsheet). None unless a model lists
    # its own.
    def export_group_by_keys
      []
    end

    # Group-by keys whose sheets are named by the stored value (e.g. an
    # enum's key) rather than its translated label - for labels too long
    # for Excel's 31-character sheet names. The cells still show the label.
    def export_sheet_name_raw_keys
      []
    end

    # Polymorphic associations an #export_row writes as two columns: the
    # "<name>_type" key holds the target's class name and the "<name>" key
    # its long_label. See #export_heading for their headings. None unless a
    # model lists its own.
    def export_polymorphic_associations
      []
    end

    # A spreadsheet export's heading for an #export_row key. A polymorphic
    # association's type column is headed by the association's own name,
    # and its long_label column by that name with the shared "Label" text
    # (exports.association_label); any other key by its attribute name.
    def export_heading(key, locale: I18n.locale)
      key = key.to_s
      association = key.delete_suffix("_type")
      if association != key && association.in?(export_polymorphic_associations)
        human_attribute_name(association, locale: locale)
      elsif key.in?(export_polymorphic_associations)
        I18n.t("exports.association_label", locale: locale,
          association: human_attribute_name(key, locale: locale), label: I18n.t("show.label", locale: locale))
      else
        human_attribute_name(key, locale: locale)
      end
    end

    # Whether an #export_row key holds a polymorphic association's class
    # name, written to a spreadsheet as that class's translated model name.
    def export_polymorphic_type_key?(key)
      key = key.to_s
      key.end_with?("_type") && key.delete_suffix("_type").in?(export_polymorphic_associations)
    end
  end

  # This record's row in an export's content - a stable "id" plus
  # whichever fields matter for this model. No sensible generic default -
  # every includer implements its own.
  def export_row
    raise NotImplementedError, "#{self.class} must implement #export_row"
  end
end
