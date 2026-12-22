class CreateInstrumentTemperatureGauge < ActiveRecord::Migration[8.0]
  def change
    create_table :instrument_temperature_gauges do |t|
      t.integer :sensor_type, null: false
      t.integer :temperature_unit
      t.float :range_min, null: false
      t.float :range_max, null: false
      t.integer :stem_length
      t.integer :stem_type
      t.integer :dial_size
      t.integer :connection_type
      t.integer :connection_size
      t.integer :case_material
      t.integer :stem_material
      t.string :ingress_protection
      t.jsonb :accessories
      t.text :notes
      t.timestamps
    end
  end
end