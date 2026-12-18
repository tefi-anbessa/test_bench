# frozen_string_literal: true

# One row of an Order's affected-documents list (see
# .claude/plans/change-management-engine.md) - same shape as
# ChangeManagement::ProposalDocument, defaulted from the originating
# Proposal's own rows at creation (see Order#copy_proposal_documents),
# then independently editable.
module ChangeManagement
  class OrderDocument < ApplicationRecord
    belongs_to :order, class_name: "ChangeManagement::Order"
    belongs_to :document

    validates :document_id, uniqueness: { scope: :order_id }
  end
end
