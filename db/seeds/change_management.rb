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
  name: "Change Request",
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
        { to: :approved, name: "Approve", code: "approve_to_proposal" },
        # "and close" - the rejected stage below is terminal (no
        # transitions out of it at all), so firing this ends the
        # workflow, not just a step within it. A distinct code from the
        # generic "reject" every other workflow's own (non-terminal)
        # Reject transition uses - Workflows::Transition#display_name
        # prefers a translation over the literal name: for a global
        # workflow, and "reject" already has one ("Reject", with no
        # "and close") that would otherwise silently win and mask this.
        { to: :rejected, name: "Reject and close", code: "reject_and_close", comment_required: true }
      ] },
    # "raise_proposal", not the shared "approved" code every terminal
    # Checking-stage approval elsewhere reuses (e.g. simple_review) -
    # same literal string would otherwise share that code's "Approved"
    # translation, masking this stage's own distinct "Raise Proposal"
    # name - see Workflows::Transition#display_name.
    { key: :approved, name: "Raise Proposal", code: "raise_proposal", position: 1 },
    { key: :rejected, name: "Rejected", code: "rejected", position: 2 }
  ]
)

# Develop -> Submitted is a single lead-discipline-designer stage (unlike
# change_request_intake above, there's no separate "raised" stage before
# it - raising a Proposal at all already requires PM/admin, see
# ChangeManagement::ProposalPolicy#user_can_initiate?, so creation itself
# already represents entering this workflow at its first real stage).
# Submitted is :project_manager/project-scoped throughout, replacing the
# original design's discipline-scoped :approver - review authority for a
# Proposal rests with the project manager, not a separate approver role.
seed_workflow(
  code: "change_proposal_review",
  name: "Change Proposal",
  stages: [
    { key: :develop, name: "Develop", code: "develop", position: 0, initial: true, required_role: "designer",
      transitions: [{ to: :submitted, name: "Submit", code: "submit_for_review" }] },
    { key: :submitted, name: "Submitted", code: "submitted", position: 1,
      required_role: "project_manager", required_role_scope: "project",
      transitions: [
        # "Firing" this one navigates to the new Order form (prefilled
        # with this proposal) instead of updating current_stage directly -
        # see ChangeManagement::Proposal's own workflow_action declaration
        # (matched by this code) and ChangeManagement::Order's
        # completes_parent_transition declaration, which actually
        # advances this stage once that Order is really created. Same
        # idiom as change_request_intake's own approve_to_proposal
        # transition - see its comment. No translation exists for this
        # code, so display_name already falls back to this literal name
        # safely (see "reject_and_close"'s own comment above for the
        # failure mode this avoids).
        { to: :order_raised, name: "Approve", code: "approve_to_order" },
        { to: :develop, name: "Request Revision", code: "request_revision", comment_required: true },
        # "and close" - see change_request_intake's own "reject_and_close"
        # comment above for why this needs its own distinct code too.
        { to: :rejected, name: "Reject and close", code: "reject_and_close", comment_required: true }
      ] },
    { key: :rejected, name: "Rejected", code: "rejected", position: 2 },
    { key: :order_raised, name: "Raise Order", code: "order_raised", position: 3 }
  ]
)

# Design -> Submitted -> Approval, same shape as the Issue engine's own
# Formal Approval workflow (db/seeds/compliance_strategies.rb) -
# :designer develops, :checker checks, :approver gives final sign-off,
# each discipline-scoped (Order's own discipline delegates to its
# originating Proposal's - see ChangeManagement::Order#discipline). No
# separate "raised" stage before Design, same reasoning as Proposal's
# own Develop stage above - only PM/admin may raise an Order at all.
seed_workflow(
  code: "change_order_implementation",
  name: "Change Order",
  stages: [
    { key: :implement, name: "Design", code: "implement", position: 0, initial: true, required_role: "designer",
      transitions: [{ to: :submitted, name: "Submit for Checking", code: "submit_for_checking" }] },
    { key: :submitted, name: "Submitted", code: "submitted", position: 1, required_role: "checker",
      transitions: [
        # "check" (not the generic "approve" its own Approval-stage
        # sibling below uses) - see compliance_strategies.rb's
        # client_approval workflow for the same checker/approver split
        # and the masking reason "check"/"return" need distinct codes.
        { to: :approval, name: "Check", code: "check" },
        { to: :implement, name: "Request Revision", code: "request_revision", comment_required: true }
      ] },
    { key: :approval, name: "Approval", code: "approval", position: 2, required_role: "approver",
      transitions: [
        { to: :issued, name: "Approve", code: "approve" },
        { to: :implement, name: "Request Revision", code: "request_revision", comment_required: true },
        # "and close" - cancellation now only happens here, at final
        # Approval, not from Implement/Submitted as the original design
        # allowed. Distinct code from "cancel" for the same
        # display_name-masking reason as "reject_and_close" above.
        { to: :cancelled, name: "Cancel and close", code: "cancel_and_close", comment_required: true }
      ] },
    { key: :issued, name: "Issued", code: "issued", position: 3 },
    { key: :cancelled, name: "Cancelled", code: "cancelled", position: 4 }
  ]
)
