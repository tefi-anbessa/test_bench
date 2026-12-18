class CreateChangeManagementOrder < ActiveRecord::Migration[8.0]
  def change
    create_table :change_management_orders do |t|
      t.text :description
      t.references :proposal, foreign_key: { to_table: :change_management_proposals }, null: false,
        index: { unique: true }
      t.references :workflow, foreign_key: true, null: false
      t.references :current_stage, foreign_key: { to_table: :workflow_stages }
      t.timestamps
    end
  end
end