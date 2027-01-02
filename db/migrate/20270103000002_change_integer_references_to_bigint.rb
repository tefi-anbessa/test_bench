# Reference columns that are still 4-byte integers, changed to bigint to
# match every primary key they point to. Null constraints, defaults,
# indexes and foreign keys are kept.
class ChangeIntegerReferencesToBigint < ActiveRecord::Migration[8.0]
  COLUMNS = {
    cables: %i[from_id to_id cable_type_id],
    electrical_circuits: %i[electrical_switchboard_id],
    electrical_demands: %i[demandable_id],
    roles: %i[resource_id],
    tags: %i[discipline_id tagable_id],
    users_roles: %i[user_id role_id]
  }.freeze

  def up
    COLUMNS.each do |table, columns|
      columns.each { |column| change_column table, column, :bigint }
    end
  end

  def down
    COLUMNS.each do |table, columns|
      columns.each { |column| change_column table, column, :integer }
    end
  end
end
