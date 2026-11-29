class RemoveRequiredRoleFromDisciplines < ActiveRecord::Migration[8.0]
  def change
    remove_index :disciplines, :required_role if index_exists?(:disciplines, :required_role)

    remove_column :disciplines, :required_role, :string
  end
end
