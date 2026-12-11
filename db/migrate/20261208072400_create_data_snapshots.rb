class CreateDataSnapshots < ActiveRecord::Migration[8.0]
  def change
    create_table :data_snapshots do |t|
      t.references :transition_event, null: false, foreign_key: { to_table: :workflow_transition_events }
      t.boolean :full_snapshot, null: false, default: false
      t.jsonb :data
      t.string :schema_version
      t.boolean :file_unchanged, null: false, default: false
      t.timestamps
    end
  end
end
