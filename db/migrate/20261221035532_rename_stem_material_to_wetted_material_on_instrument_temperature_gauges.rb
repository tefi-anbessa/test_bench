class RenameStemMaterialToWettedMaterialOnInstrumentTemperatureGauges < ActiveRecord::Migration[8.0]
  def change
    rename_column :instrument_temperature_gauges, :stem_material, :wetted_material
  end
end
