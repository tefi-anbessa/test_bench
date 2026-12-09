class CreateDataSnapshotSources < ActiveRecord::Migration[8.0]
  def change
    create_table :data_snapshot_sources do |t|
      t.references :document, null: false, foreign_key: true, index: { unique: true }
      t.integer :content_model, null: false

      t.timestamps
    end
  end
end
