class WidenTagSerialToSixDigits < ActiveRecord::Migration[8.0]
  # full_tag and loop_id are stored generated columns, which Postgres can't
  # alter in place, so both are dropped and re-added with the new width.
  def up
    rebuild_generated_columns(6)
  end

  def down
    rebuild_generated_columns(4)
  end

  private

    def rebuild_generated_columns(width)
      remove_index :tags, name: "index_tags_on_discipline_and_full_tag"
      remove_index :tags, name: "index_tags_on_loop_id"
      remove_column :tags, :full_tag
      remove_column :tags, :loop_id

      add_column :tags, :full_tag, :virtual,
                 type: :string,
                 as: "COALESCE(prefix, '') || LPAD(serial::text, #{width}, '0') || COALESCE(suffix, '')",
                 stored: true
      add_column :tags, :loop_id, :virtual,
                 type: :string,
                 as: "UPPER(LEFT(COALESCE(prefix, ''), 1)) || LPAD(serial::text, #{width}, '0')",
                 stored: true

      add_index :tags, [:discipline_id, :full_tag], unique: true, name: "index_tags_on_discipline_and_full_tag"
      add_index :tags, :loop_id, name: "index_tags_on_loop_id"
    end
end
