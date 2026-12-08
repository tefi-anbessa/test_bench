# Workflow#clone_for deliberately creates a second row sharing the same
# code under a different project - the plain global unique index on
# `code` this table was created with blocks that outright. Replaced with
# two indexes: one scoped to (project_id, code) for per-project rows, and
# a partial one scoped to `code` WHERE project_id IS NULL - a plain
# (project_id, code) index alone wouldn't stop two *global* rows sharing a
# code, since SQL NULLs are never equal to each other for uniqueness
# purposes.
class ScopeWorkflowCodeUniquenessToProject < ActiveRecord::Migration[8.0]
  def up
    remove_index :workflows, :code
    add_index :workflows, [:project_id, :code], unique: true
    add_index :workflows, :code, unique: true, where: "project_id IS NULL",
      name: "index_workflows_on_code_when_global"
  end

  def down
    remove_index :workflows, name: "index_workflows_on_code_when_global"
    remove_index :workflows, column: [:project_id, :code]
    add_index :workflows, :code, unique: true
  end
end
