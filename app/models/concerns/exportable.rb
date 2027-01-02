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

    # #export_row keys whose value is a class name (e.g. a polymorphic
    # *_type column), written to a spreadsheet as that class's translated
    # model name.
    def export_model_name_keys
      []
    end
  end

  # This record's row in an export's content - a stable "id" plus
  # whichever fields matter for this model. No sensible generic default -
  # every includer implements its own.
  def export_row
    raise NotImplementedError, "#{self.class} must implement #export_row"
  end
end
