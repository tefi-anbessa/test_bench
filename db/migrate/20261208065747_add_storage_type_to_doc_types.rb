class AddStorageTypeToDocTypes < ActiveRecord::Migration[8.0]
  def up
    add_column :doc_types, :storage_type, :integer
    execute "UPDATE doc_types SET storage_type = 1 WHERE storage_type IS NULL"
    change_column_null :doc_types, :storage_type, false
  end

  def down
    remove_column :doc_types, :storage_type
  end
end
