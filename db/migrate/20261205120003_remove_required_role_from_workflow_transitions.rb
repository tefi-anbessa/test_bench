class RemoveRequiredRoleFromWorkflowTransitions < ActiveRecord::Migration[8.0]
  def change
    remove_column :workflow_transitions, :required_role, :string, null: false
  end
end
