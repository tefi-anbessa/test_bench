# The affected-documents list for an Order (see
# .claude/plans/change-management-engine.md) - defaulted from its
# originating Proposal's own ProposalDocument rows at creation (a
# one-time copy, not a live link), then independently editable. Same
# shape as ChangeManagementProposalDocuments - no extra columns.
class CreateChangeManagementOrderDocuments < ActiveRecord::Migration[8.0]
  def change
    create_table :change_management_order_documents do |t|
      t.references :order, foreign_key: { to_table: :change_management_orders }, null: false
      t.references :document, foreign_key: true, null: false
      t.timestamps
    end
    add_index :change_management_order_documents, [:order_id, :document_id], unique: true,
      name: "index_cm_order_documents_on_order_and_document"
  end
end
