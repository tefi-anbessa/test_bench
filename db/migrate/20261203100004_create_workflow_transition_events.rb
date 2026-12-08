class CreateWorkflowTransitionEvents < ActiveRecord::Migration[8.0]
  def change
    create_table :workflow_transition_events do |t|
      t.references :transition, null: false, foreign_key: { to_table: :workflow_transitions }
      t.references :issuable, polymorphic: true, null: false
      t.references :user, null: false, foreign_key: true
      t.text :comment
      t.timestamps
    end
  end
end
