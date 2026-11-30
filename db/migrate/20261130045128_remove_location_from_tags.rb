class RemoveLocationFromTags < ActiveRecord::Migration[8.0]
  def change
    remove_column :tags, :location, :string
  end
end
