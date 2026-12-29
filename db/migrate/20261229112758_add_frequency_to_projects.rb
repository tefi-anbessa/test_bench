class AddFrequencyToProjects < ActiveRecord::Migration[8.0]
  def change
    add_column :projects, :frequency, :integer
  end
end
