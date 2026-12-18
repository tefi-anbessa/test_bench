# The Change Order that authorized a revision, if any (see
# .claude/plans/change-management-engine.md and Issue#change_order) -
# absent for an informal correction, shared through the normal revision
# history with no extra gate.
class AddChangeOrderToIssues < ActiveRecord::Migration[8.0]
  def change
    add_reference :issues, :change_order, foreign_key: { to_table: :change_management_orders }
  end
end
