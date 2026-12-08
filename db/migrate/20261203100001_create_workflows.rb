class CreateWorkflows < ActiveRecord::Migration[8.0]
  def change
    create_table :workflows do |t|
      t.references :project, null: true, foreign_key: true
      t.string :name, null: false
      t.string :code, null: false
      t.timestamps
    end
    add_index :workflows, :code, unique: true
  end
end
