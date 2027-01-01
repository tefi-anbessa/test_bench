class AddLabelSettingsToProjects < ActiveRecord::Migration[8.0]
  # Existing projects are backfilled with the presentation they already had.
  # The column defaults are then removed, so every new project has to set
  # all four explicitly.
  def change
    add_column :projects, :label_separator, :string, null: false, default: "-"
    add_column :projects, :tag_prefix_separator, :string, null: false, default: ""
    add_column :projects, :tag_suffix_separator, :string, null: false, default: ""
    add_column :projects, :tag_serial_digits, :integer, null: false, default: 4

    change_column_default :projects, :label_separator, from: "-", to: nil
    change_column_default :projects, :tag_prefix_separator, from: "", to: nil
    change_column_default :projects, :tag_suffix_separator, from: "", to: nil
    change_column_default :projects, :tag_serial_digits, from: 4, to: nil
  end
end
