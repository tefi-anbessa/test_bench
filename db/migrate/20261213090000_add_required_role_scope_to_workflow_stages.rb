# frozen_string_literal: true

# Generalizes Workflows::Stage#required_role beyond discipline-scoped
# roles (designer/approver/etc.) to also support project-scoped ones
# (project_manager/project_admin/etc.) - needed for
# ChangeManagement::Request's own intake workflow, whose "Reject"
# transition must be gated by project_manager/admin, not any discipline
# role (Request has no discipline at all). Defaults every existing stage
# to "discipline", preserving current behavior for Issue/Proposal/Order
# workflows unchanged.
class AddRequiredRoleScopeToWorkflowStages < ActiveRecord::Migration[8.0]
  def change
    add_column :workflow_stages, :required_role_scope, :string, null: false, default: "discipline"
  end
end
