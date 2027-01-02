# Deletes finished import batches (status 3, imported, and 4, aborted)
# and the row_count column only a finished batch recorded.
class RemoveFinishedImportBatches < ActiveRecord::Migration[8.0]
  def up
    execute "DELETE FROM import_batches WHERE status IN (3, 4)"
    remove_column :import_batches, :row_count
  end

  def down
    add_column :import_batches, :row_count, :integer
  end
end
