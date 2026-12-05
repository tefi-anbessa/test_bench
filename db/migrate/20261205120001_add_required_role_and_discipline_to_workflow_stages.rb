# Moves required_role from workflow_transitions onto workflow_stages (see
# 20261205120003_remove_required_role_from_workflow_transitions.rb), and
# adds an optional discipline pin for stages that aren't about the
# issuable's own discipline. Both stay nullable - a stage with no
# outgoing transitions has nobody left to authorize, so required_role
# isn't forced; discipline is never required (nil means "the issuable's
# own").
class AddRequiredRoleAndDisciplineToWorkflowStages < ActiveRecord::Migration[8.0]
  def change
    add_column :workflow_stages, :required_role, :string
    add_reference :workflow_stages, :discipline, foreign_key: true
  end
end
