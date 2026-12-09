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
    # Every record of this model belonging to the given discipline.
    # Default assumes a direct or through: :tag discipline association -
    # true of every Tagable model. Override where that doesn't hold (e.g.
    # Electrical::Demand, which only reaches discipline through its tag).
    def export_scope(discipline)
      where(discipline: discipline)
    end
  end

  # This record's row in an export's content - a stable "id" plus
  # whichever fields matter for this model. No sensible generic default -
  # every includer implements its own.
  def export_row
    raise NotImplementedError, "#{self.class} must implement #export_row"
  end
end
