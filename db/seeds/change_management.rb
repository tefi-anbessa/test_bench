# Seeds the two Workflows ChangeManagement::Proposal/Order reuse directly
# (see .claude/plans/change-management-engine.md) - same idiom as
# db/seeds/compliance_strategies.rb's seed_workflow helper (required
# first by db/seeds.rb, so it's already defined here). No ComplianceStrategy
# involved - neither model accumulates multiple milestones the way a
# Document's many Issues do, so there's nothing for that extra layer to do.
#
# No "draft"/"submit" stage on either workflow: only PM/Admin may create a
# Proposal or Order at all (see
# ChangeManagement::ProposalPolicy#user_can_initiate?), so creation itself
# already represents entering the workflow at its first real stage.
#
# required_role is deliberately a lead-discipline role throughout
# (designer/approver), never project_manager -
# Workflows::TransitionPolicy checks required_role against the
# issuable's own discipline (Workflows::Stage#discipline_code left blank
# here, so it falls back to issuable.discipline), never against a
# project-scoped role.

seed_workflow(
  code: "change_proposal_review",
  name: "Change Proposal Review",
  stages: [
    { key: :submitted, name: "Submitted", code: "submitted", position: 0, initial: true, required_role: "approver",
      transitions: [
        { to: :approved, name: "Approve", code: "approve" },
        { to: :needs_revision, name: "Request Revision", code: "request_revision", comment_required: true },
        { to: :rejected, name: "Reject", code: "reject", comment_required: true }
      ] },
    { key: :approved, name: "Approved", code: "approved", position: 1 },
    { key: :needs_revision, name: "Needs Revision", code: "needs_revision", position: 2, required_role: "designer",
      transitions: [{ to: :submitted, name: "Resubmit", code: "resubmit" }] },
    { key: :rejected, name: "Rejected", code: "rejected", position: 3 }
  ]
)

seed_workflow(
  code: "change_order_implementation",
  name: "Change Order Implementation",
  stages: [
    { key: :raised, name: "Raised", code: "raised", position: 0, initial: true, required_role: "designer",
      transitions: [
        { to: :in_progress, name: "Begin Implementation", code: "begin_implementation" },
        { to: :cancelled, name: "Cancel", code: "cancel", comment_required: true }
      ] },
    { key: :in_progress, name: "In Progress", code: "in_progress", position: 1, required_role: "designer",
      transitions: [
        { to: :completed, name: "Complete", code: "complete" },
        { to: :cancelled, name: "Cancel", code: "cancel", comment_required: true }
      ] },
    { key: :completed, name: "Completed", code: "completed", position: 2 },
    { key: :cancelled, name: "Cancelled", code: "cancelled", position: 3 }
  ]
)
