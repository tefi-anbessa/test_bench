# Backfills each stage's required_role from one of its own outgoing
# transitions, before the column is removed from workflow_transitions
# entirely. Every stage with any outgoing transitions in existing data
# (the seeded "Simple Review" workflow) already has all of them sharing
# one role, so taking the first is exact, not a guess. A stage with no
# outgoing transitions (e.g. a terminal "Approved" stage) has nothing to
# backfill from and is left blank - nobody needs to leave it.
class BackfillWorkflowStageRequiredRole < ActiveRecord::Migration[8.0]
  def up
    Workflows::Stage.find_each do |stage|
      transition = stage.transitions.first
      stage.update_column(:required_role, transition.required_role) if transition
    end
  end

  def down
    # Intentionally left in place - required_role on workflow_stages is
    # dropped by the migration before this one's down, if ever run in
    # reverse; nothing to undo here specifically.
  end
end
