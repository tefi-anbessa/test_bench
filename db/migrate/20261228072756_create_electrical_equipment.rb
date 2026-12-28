class CreateElectricalEquipment < ActiveRecord::Migration[8.0]
  def change
    create_table :electrical_equipment do |t|
      t.string :equipment_type, null: false
      t.string :ingress_protection
      t.jsonb :additional_data
      t.text :notes
      t.timestamps
    end
  end
end