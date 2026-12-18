# frozen_string_literal: true

# Gives ChangeManagement::Request its own intake Workflow (Pending ->
# Proposed/Rejected), via WorkflowProgressable - same shape as Proposal/
# Order's own workflow_id/current_stage_id columns. Both nullable at the
# DB level (matching Proposal/Order's own columns) even though
# WorkflowProgressable's `belongs_to :workflow` is required at the model
# level - Request#set_default_workflow (before_validation) fills it in
# automatically before that validation ever runs, same as every other
# :project-nested resource's foundational references.
class AddWorkflowToChangeManagementRequests < ActiveRecord::Migration[8.0]
  def change
    add_reference :change_management_requests, :workflow, foreign_key: true
    add_reference :change_management_requests, :current_stage, foreign_key: { to_table: :workflow_stages }
  end
end
