class RenameIssuesCodeToRevisionCode < ActiveRecord::Migration[8.0]
  def change
    rename_column :issues, :code, :revision_code
  end
end
