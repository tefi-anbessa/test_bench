# Reverts an over-eager deviation from the generator's plain
# --nesting=project output (see .claude/plans/change-management-engine.md) -
# NestedResourcesController#new_resource/#create_resource builds via
# `@parent.change_management_proposals.build()`/`...orders.build()`,
# which needs a real project_id column for Rails' has_many/belongs_to
# machinery to set automatically (ProjectResourcePolicy::Scope also hard-
# codes `where(project_id: ...)`). Deriving #project from #request/
# #proposal instead was the original plan, but that only works for
# reads, not for how every other :project-nested resource in this app
# actually gets built - so project_id goes back to being a real,
# generator-standard column after all. No drift risk despite being a
# real column: it's set once, automatically, at build time (before the
# user even picks a request/proposal), and attr_readonly afterward - see
# Proposal#request_belongs_to_own_project/Order#proposal_belongs_to_own_project
# for the defensive check against direct tampering.
class AddProjectToChangeManagementProposalsAndOrders < ActiveRecord::Migration[8.0]
  def change
    add_reference :change_management_proposals, :project, foreign_key: true, null: false
    add_reference :change_management_orders, :project, foreign_key: true, null: false
  end
end
