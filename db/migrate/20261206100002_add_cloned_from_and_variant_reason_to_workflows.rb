# cloned_from records lineage ("what standard workflow was this cloned
# from") for display; variant_reason is a required free-text note on any
# project-owned Workflow explaining why it exists. Neither is load-bearing
# for how a workflow gets used - see Issue#effective_workflow.
class AddClonedFromAndVariantReasonToWorkflows < ActiveRecord::Migration[8.0]
  def change
    add_reference :workflows, :cloned_from, null: true, foreign_key: { to_table: :workflows }
    add_column :workflows, :variant_reason, :string
  end
end
