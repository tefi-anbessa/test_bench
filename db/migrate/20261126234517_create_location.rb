class CreateLocation < ActiveRecord::Migration[8.0]
  def change
    create_table :locations do |t|
      t.string :name, null: false
      t.text :description
      t.integer :exposure
      t.text :exposure_notes
      t.integer :corrosivity
      t.text :corrosivity_notes
      t.references :project, foreign_key: true
      t.timestamps
    end
    add_index :locations, [:project_id, :name], unique: true
  end
end