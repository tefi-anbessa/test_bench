class AddLocationToTags < ActiveRecord::Migration[8.0]
  def change
    add_reference :tags, :location, null: true, foreign_key: true
  end
end
