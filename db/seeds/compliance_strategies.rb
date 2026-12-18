# Seeds the standard Workflow/ComplianceStrategy catalog this app ships
# with. Deliberately plain Ruby, not config/constants/*.yml - this data is
# read exactly once, right here, to create ordinary ActiveRecord rows;
# nothing else in the app ever looks it up again afterwards, so it doesn't
# fit the Constants system (which exists for things consulted repeatedly
# at runtime - see docs/CONSTANTS.md). Idempotent, so re-running
# `bin/rails db:seed` is always safe.
#
# "Simple Review" was originally seeded by a migration
# (db/migrate/20261203100008_seed_simple_review_workflow.rb) - that
# migration is left alone since it already ran, but this file is now the
# authoritative, migration-independent place this data lives going
# forward, and re-creates "Simple Review" too if it's ever missing (e.g.
# a fresh database built from schema.rb, with migration history
# discarded).

# Finds or builds a global (project-less) Workflow with the given stages,
# wiring each stage's outgoing transitions by the `key:` used to name it
# below. No-ops if a workflow with this code already exists - this never
# edits one in place.
#
# Each stage/transition/step's `code:` is its translation key (see
# Workflows::Stage#display_name et al) - a stable identifier distinct from
# its (locale-default) `name:`, reused across workflows wherever the same
# concept recurs (e.g. every "Checking" stage shares one translation).
def seed_workflow(code:, name:, stages:)
  return Workflow.find_by(code: code, project: nil) if Workflow.exists?(code: code, project: nil)

  workflow = Workflow.create!(code: code, name: name, project: nil)
  by_key = stages.each_with_object({}) do |stage, memo|
    memo[stage[:key]] = workflow.stages.create!(
      name: stage[:name],
      code: stage[:code],
      position: stage[:position],
      initial: stage.fetch(:initial, false),
      required_role: stage[:required_role],
      required_role_scope: stage.fetch(:required_role_scope, "discipline")
    )
  end
  stages.each do |stage|
    Array(stage[:transitions]).each do |transition|
      Workflows::Transition.create!(
        from_stage: by_key.fetch(stage[:key]),
        to_stage: by_key.fetch(transition[:to]),
        name: transition[:name],
        code: transition[:code],
        comment_required: transition.fetch(:comment_required, false)
      )
    end
  end
  workflow
end

# Finds or builds a ComplianceStrategy with the given ordered milestones,
# each naming a workflow_code already seeded by seed_workflow above.
# No-ops if a strategy with this code already exists.
def seed_compliance_strategy(code:, name:, steps:)
  return if ComplianceStrategy.exists?(code: code)

  strategy = ComplianceStrategy.create!(code: code, name: name)
  steps.each_with_index do |step, index|
    workflow = Workflow.find_by!(code: step[:workflow_code], project: nil)
    strategy.steps.create!(name: step[:name], code: step[:code], workflow: workflow, position: index)
  end
end

# === Workflows ===

seed_workflow(
  code: "simple_review",
  name: "Simple Review",
  stages: [
    { key: :draft, name: "Draft", code: "draft", position: 0, initial: true, required_role: "designer",
      transitions: [{ to: :checking, name: "Submit", code: "submit_for_checking" }] },
    { key: :checking, name: "Checking", code: "checking", position: 1, required_role: "checker",
      transitions: [
        { to: :approved, name: "Check", code: "check" },
        { to: :draft, name: "Return", code: "return", comment_required: true }
      ] },
    { key: :approved, name: "Approved", code: "approved", position: 2 }
  ]
)

# ISO 19650's "Suitable for Coordination" milestone - an early, lighter
# check (no sign-off tier at all) that a document's basic coordination
# (clash-free, correctly positioned/referenced) is in order before it
# goes on to the heavier Simple/Formal Review milestones below. Pre-dates
# this session's change-management work entirely.
seed_workflow(
  code: "coordination_check",
  name: "Coordination Check",
  stages: [
    { key: :draft, name: "Draft", code: "draft", position: 0, initial: true, required_role: "designer",
      transitions: [{ to: :coordinated, name: "Submit", code: "submit_for_coordination" }] },
    { key: :coordinated, name: "Coordinated", code: "coordinated", position: 1 }
  ]
)

# Checking, then two separate sign-off stages - lead engineer approval and
# client approval. Both currently gated by the same :approver role (no
# :client_approver role exists yet - a real but intentionally deferred
# distinction, see .claude/plans/workflow-engine.md), so the same
# accredited approver can clear both if the project allows it, but each
# is still its own stage/transition, giving two separate, auditable
# sign-off events either way.
seed_workflow(
  code: "formal_approval",
  name: "Formal Approval",
  stages: [
    { key: :draft, name: "Draft", code: "draft", position: 0, initial: true, required_role: "designer",
      transitions: [{ to: :checking, name: "Submit", code: "submit_for_checking" }] },
    { key: :checking, name: "Checking", code: "checking", position: 1, required_role: "checker",
      transitions: [
        { to: :lead_engineer_approval, name: "Check", code: "check" },
        { to: :draft, name: "Return", code: "return", comment_required: true }
      ] },
    { key: :lead_engineer_approval, name: "Lead Engineer Approval", code: "lead_engineer_approval", position: 2, required_role: "approver",
      transitions: [
        { to: :stage_approved, name: "Approve", code: "approve" },
        { to: :draft, name: "Return", code: "return", comment_required: true }
      ] },
    { key: :stage_approved, name: "Stage Approved", code: "stage_approved", position: 3 }
  ]
)

# Same Draft/Checking/Approval chain as formal_approval - a separate,
# standalone workflow (not an edit of formal_approval in place), adding
# one more sign-off tier, :client, after the lead engineer's own
# Approval - see docs/ROLES_AND_PERMISSIONS.md's "Issue: Client Review"
# graph, which this follows exactly. "Return" is a distinct code from
# "reject" (reused by every other review stage's own backward
# transition) precisely so its own translation doesn't mask this
# workflow's literal "Return" name - see change_management.rb's
# "reject_and_close"/"cancel_and_close" comments for the same masking
# failure mode.
seed_workflow(
  code: "client_approval",
  name: "Client Review",
  stages: [
    { key: :draft, name: "Draft", code: "draft", position: 0, initial: true, required_role: "designer",
      transitions: [{ to: :checking, name: "Submit", code: "submit_for_checking" }] },
    { key: :checking, name: "Checking", code: "checking", position: 1, required_role: "checker",
      transitions: [
        { to: :approval, name: "Check", code: "check" },
        { to: :draft, name: "Return", code: "return", comment_required: true }
      ] },
    { key: :approval, name: "Approval", code: "approval", position: 2, required_role: "approver",
      transitions: [
        { to: :client_review, name: "Approve", code: "approve" },
        { to: :draft, name: "Return", code: "return", comment_required: true }
      ] },
    { key: :client_review, name: "Client Review", code: "client_review", position: 3, required_role: "client",
      transitions: [
        { to: :issued, name: "Approve", code: "approve" },
        { to: :draft, name: "Return", code: "return", comment_required: true }
      ] },
    { key: :issued, name: "Issued", code: "issued", position: 4 }
  ]
)

seed_workflow(
  code: "construction_issue",
  name: "Construction Issue",
  stages: [
    { key: :draft, name: "Draft", code: "draft", position: 0, initial: true, required_role: "designer",
      transitions: [{ to: :checking, name: "Submit", code: "submit_for_checking" }] },
    { key: :checking, name: "Checking", code: "checking", position: 1, required_role: "checker",
      transitions: [
        { to: :lead_engineer_approval, name: "Check", code: "check" },
        { to: :draft, name: "Return", code: "return", comment_required: true }
      ] },
    { key: :lead_engineer_approval, name: "Lead Engineer Approval", code: "lead_engineer_approval", position: 2, required_role: "approver",
      transitions: [
        { to: :issued_for_construction, name: "Approve", code: "approve" },
        { to: :draft, name: "Return", code: "return", comment_required: true }
      ] },
    { key: :issued_for_construction, name: "Issued for Construction", code: "issued_for_construction", position: 3 }
  ]
)

seed_workflow(
  code: "as_built_capture",
  name: "As-Built Capture",
  stages: [
    { key: :draft, name: "Draft", code: "draft", position: 0, initial: true, required_role: "designer",
      transitions: [{ to: :verified, name: "Submit", code: "submit_for_verification" }] },
    { key: :verified, name: "Verified", code: "verified", position: 1, required_role: "checker" }
  ]
)

# === Compliance strategies ===

seed_compliance_strategy(
  code: "simple_review",
  name: "Simple Review",
  steps: [
    { name: "Issued for Review", code: "issued_for_review", workflow_code: "simple_review" }
  ]
)

seed_compliance_strategy(
  code: "client_approval",
  name: "Client Review",
  steps: [
    { name: "Client Review", code: "client_review", workflow_code: "client_approval" }
  ]
)

seed_compliance_strategy(
  code: "iso_19650",
  name: "ISO 19650",
  steps: [
    { name: "Suitable for Coordination", code: "suitable_for_coordination", workflow_code: "coordination_check" },
    { name: "Suitable for Review and Comment", code: "suitable_for_review_and_comment", workflow_code: "simple_review" },
    { name: "Suitable for Stage Approval", code: "suitable_for_stage_approval", workflow_code: "formal_approval" },
    { name: "Authorized and Accepted", code: "authorized_and_accepted", workflow_code: "construction_issue" }
  ]
)

seed_compliance_strategy(
  code: "epc",
  name: "EPC Project",
  steps: [
    { name: "Issued for Review", code: "issued_for_review", workflow_code: "simple_review" },
    { name: "Issued for Approval", code: "issued_for_approval", workflow_code: "formal_approval" },
    { name: "Issued for Construction", code: "issued_for_construction", workflow_code: "construction_issue" },
    { name: "As-Built Record", code: "as_built_record", workflow_code: "as_built_capture" }
  ]
)
