class RemoveCatalogRequiredRoleFromDisciplines < ActiveRecord::Migration[8.0]
  def change
    remove_index :disciplines, :catalog_required_role if index_exists?(:disciplines, :catalog_required_role)

    remove_column :disciplines, :catalog_required_role, :string
  end
end
