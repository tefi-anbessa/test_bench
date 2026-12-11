# The affected-documents list for a Proposal (see
# .claude/plans/change-management-engine.md) - the first genuine M:N join
# table in this codebase; every existing through: association elsewhere
# rides a plain hierarchical FK chain instead. No extra columns - just
# the two FKs.
class CreateChangeManagementProposalDocuments < ActiveRecord::Migration[8.0]
  def change
    create_table :change_management_proposal_documents do |t|
      t.references :proposal, foreign_key: { to_table: :change_management_proposals }, null: false
      t.references :document, foreign_key: true, null: false
      t.timestamps
    end
    add_index :change_management_proposal_documents, [:proposal_id, :document_id], unique: true,
      name: "index_cm_proposal_documents_on_proposal_and_document"
  end
end
