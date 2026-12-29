class AddFrequencyToElectricalDemands < ActiveRecord::Migration[8.0]
  def change
    add_column :electrical_demands, :frequency, :integer
  end
end
