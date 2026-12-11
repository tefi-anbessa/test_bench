class ChangeContentModelToStringOnDataSnapshotSources < ActiveRecord::Migration[8.0]
  def up
    add_column :data_snapshot_sources, :content_model_name, :string

    execute <<~SQL
      UPDATE data_snapshot_sources SET content_model_name = CASE content_model
        WHEN 0 THEN 'Electrical::Demand'
        WHEN 1 THEN 'Electrical::Switchboard'
      END
    SQL

    change_column_null :data_snapshot_sources, :content_model_name, false
    remove_column :data_snapshot_sources, :content_model
    rename_column :data_snapshot_sources, :content_model_name, :content_model
  end

  def down
    add_column :data_snapshot_sources, :content_model_int, :integer

    execute <<~SQL
      UPDATE data_snapshot_sources SET content_model_int = CASE content_model
        WHEN 'Electrical::Demand' THEN 0
        WHEN 'Electrical::Switchboard' THEN 1
      END
    SQL

    change_column_null :data_snapshot_sources, :content_model_int, false
    remove_column :data_snapshot_sources, :content_model
    rename_column :data_snapshot_sources, :content_model_int, :content_model
  end
end
