# frozen_string_literal: true

# One row of a Proposal's affected-documents list (see
# .claude/plans/change-management-engine.md) - purely a join record, with
# no controller/policy/views of its own (same precedent as
# DataSnapshotSource). Managed from within Proposal's own form as a
# multi-select of the current project's documents.
module ChangeManagement
  class ProposalDocument < ApplicationRecord
    belongs_to :proposal, class_name: "ChangeManagement::Proposal"
    belongs_to :document

    validates :document_id, uniqueness: { scope: :proposal_id }
  end
end
