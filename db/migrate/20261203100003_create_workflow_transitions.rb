class CreateWorkflowTransitions < ActiveRecord::Migration[8.0]
  def change
    create_table :workflow_transitions do |t|
      t.references :from_stage, null: false, foreign_key: { to_table: :workflow_stages }
      t.references :to_stage, null: false, foreign_key: { to_table: :workflow_stages }
      t.string :name, null: false
      t.string :required_role, null: false
      t.boolean :comment_required, null: false, default: false
      t.timestamps
    end
  end
end
