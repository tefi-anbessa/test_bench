# Seeds the two Workflows ChangeManagement::Proposal/Order reuse directly
# (see .claude/plans/change-management-engine.md) - same idiom as
# db/seeds/compliance_strategies.rb's seed_workflow helper (required
# first by db/seeds.rb, so it's already defined here). No ComplianceStrategy
# involved - neither model accumulates multiple milestones the way a
# Document's many Issues do, so there's nothing for that extra layer to do.
#
# No "draft"/"submit" stage on either the Proposal or the Order workflow:
# only PM/Admin may create one at all (see
# ChangeManagement::ProposalPolicy#user_can_initiate?), so creation itself
# already represents entering the workflow at its first real stage.
#
# required_role on those two is a lead-discipline role throughout
# (designer/approver), resolved against the issuable's own discipline
# (Workflows::Stage#discipline_code left blank here, so it falls back to
# issuable.discipline) - see Workflows::TransitionPolicy#perform?.
#
# The Request intake workflow is different - Request has no discipline
# at all, so its stage uses required_role_scope: "project" instead,
# resolved against the issuable's project (same perform? method, the
# other branch) - see Workflows::Stage#required_role_scope's own comment
# for why this needed the engine itself extended to support it.

seed_workflow(
  code: "change_request_intake",
  name: "Change Request Intake",
  stages: [
    { key: :pending, name: "Pending", code: "pending", position: 0, initial: true,
      required_role: "project_manager", required_role_scope: "project",
      transitions: [
        # "Firing" this one navigates to the new Proposal form (prefilled
        # with this request) instead of updating current_stage directly -
        # see ChangeManagement::Request's own workflow_action declaration
        # (matched by this code) and ChangeManagement::Proposal's
        # completes_parent_transition declaration, which actually
        # advances this stage once that Proposal is really created. A
        # distinct code (not the generic "approve" every other workflow's
        # Approve transition uses) so display_name falls back to this
        # literal name instead of the shared translation - see
        # Workflows::Transition#display_name.
        { to: :approved, name: "Approved to raise a Proposal", code: "approve_to_proposal" },
        # "and close" - the rejected stage below is terminal (no
        # transitions out of it at all), so firing this ends the
        # workflow, not just a step within it.
        { to: :rejected, name: "Reject and close", code: "reject", comment_required: true }
      ] },
    { key: :approved, name: "Approved", code: "approved", position: 1 },
    { key: :rejected, name: "Rejected", code: "rejected", position: 2 }
  ]
)

seed_workflow(
  code: "change_proposal_review",
  name: "Change Proposal Review",
  stages: [
    { key: :submitted, name: "Submitted", code: "submitted", position: 0, initial: true, required_role: "approver",
      transitions: [
        { to: :approved, name: "Approve", code: "approve" },
        { to: :needs_revision, name: "Request Revision", code: "request_revision", comment_required: true },
        # "and close" - the rejected stage below is terminal (no
        # transitions out of it at all), so firing this ends the
        # workflow, not just a step within it.
        { to: :rejected, name: "Reject and close", code: "reject", comment_required: true }
      ] },
    { key: :approved, name: "Approved", code: "approved", position: 1,
      required_role: "project_manager", required_role_scope: "project",
      transitions: [
        # "Firing" this one navigates to the new Order form (prefilled
        # with this proposal) instead of updating current_stage directly -
        # see ChangeManagement::Proposal's own workflow_action declaration
        # (matched by this code) and ChangeManagement::Order's
        # completes_parent_transition declaration, which actually
        # advances this stage once that Order is really created. Same
        # idiom as change_request_intake's own approve_to_proposal
        # transition - see its comment.
        { to: :order_raised, name: "Approved to raise an Order", code: "approve_to_order" }
      ] },
    { key: :needs_revision, name: "Needs Revision", code: "needs_revision", position: 2, required_role: "designer",
      transitions: [{ to: :submitted, name: "Resubmit", code: "resubmit" }] },
    { key: :rejected, name: "Rejected", code: "rejected", position: 3 },
    { key: :order_raised, name: "Order Raised", code: "order_raised", position: 4 }
  ]
)

seed_workflow(
  code: "change_order_implementation",
  name: "Change Order Implementation",
  stages: [
    { key: :raised, name: "Raised", code: "raised", position: 0, initial: true, required_role: "designer",
      transitions: [
        { to: :in_progress, name: "Begin Implementation", code: "begin_implementation" },
        # "and close" - cancelled is terminal (no transitions out of it),
        # so firing this ends the workflow, not just a step within it.
        { to: :cancelled, name: "Cancel and close", code: "cancel", comment_required: true }
      ] },
    { key: :in_progress, name: "In Progress", code: "in_progress", position: 1, required_role: "designer",
      transitions: [
        { to: :completed, name: "Complete", code: "complete" },
        { to: :cancelled, name: "Cancel and close", code: "cancel", comment_required: true }
      ] },
    { key: :completed, name: "Completed", code: "completed", position: 2 },
    { key: :cancelled, name: "Cancelled", code: "cancelled", position: 3 }
  ]
)
