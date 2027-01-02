class AddUniqueIndexToCableTypesCode < ActiveRecord::Migration[8.0]
  def change
    add_index :cable_types, [:discipline_id, :code], unique: true
  end
end
