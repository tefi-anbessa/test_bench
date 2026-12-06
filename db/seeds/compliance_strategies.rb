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
def seed_workflow(code:, name:, stages:)
  return Workflow.find_by(code: code, project: nil) if Workflow.exists?(code: code, project: nil)

  workflow = Workflow.create!(code: code, name: name, project: nil)
  by_key = stages.each_with_object({}) do |stage, memo|
    memo[stage[:key]] = workflow.stages.create!(
      name: stage[:name],
      position: stage[:position],
      initial: stage.fetch(:initial, false),
      required_role: stage[:required_role]
    )
  end
  stages.each do |stage|
    Array(stage[:transitions]).each do |transition|
      Workflows::Transition.create!(
        from_stage: by_key.fetch(stage[:key]),
        to_stage: by_key.fetch(transition[:to]),
        name: transition[:name],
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
    strategy.steps.create!(name: step[:name], workflow: workflow, position: index)
  end
end

# === Workflows ===

seed_workflow(
  code: "simple_review",
  name: "Simple Review",
  stages: [
    { key: :draft, name: "Draft", position: 0, initial: true, required_role: "designer",
      transitions: [{ to: :checking, name: "Submit for Checking" }] },
    { key: :checking, name: "Checking", position: 1, required_role: "checker",
      transitions: [
        { to: :approved, name: "Approve" },
        { to: :draft, name: "Reject", comment_required: true }
      ] },
    { key: :approved, name: "Approved", position: 2 }
  ]
)

seed_workflow(
  code: "coordination_check",
  name: "Coordination Check",
  stages: [
    { key: :draft, name: "Draft", position: 0, initial: true, required_role: "designer",
      transitions: [{ to: :coordinated, name: "Submit for Coordination" }] },
    { key: :coordinated, name: "Coordinated", position: 1 }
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
    { key: :draft, name: "Draft", position: 0, initial: true, required_role: "designer",
      transitions: [{ to: :checking, name: "Submit for Checking" }] },
    { key: :checking, name: "Checking", position: 1, required_role: "checker",
      transitions: [
        { to: :lead_engineer_approval, name: "Approve" },
        { to: :draft, name: "Reject", comment_required: true }
      ] },
    { key: :lead_engineer_approval, name: "Lead Engineer Approval", position: 2, required_role: "approver",
      transitions: [{ to: :stage_approved, name: "Approve" }] },
    { key: :stage_approved, name: "Stage Approved", position: 3 }
  ]
)

seed_workflow(
  code: "construction_issue",
  name: "Construction Issue",
  stages: [
    { key: :draft, name: "Draft", position: 0, initial: true, required_role: "designer",
      transitions: [{ to: :checking, name: "Submit for Checking" }] },
    { key: :checking, name: "Checking", position: 1, required_role: "checker",
      transitions: [
        { to: :lead_engineer_approval, name: "Approve" },
        { to: :draft, name: "Reject", comment_required: true }
      ] },
    { key: :lead_engineer_approval, name: "Lead Engineer Approval", position: 2, required_role: "approver",
      transitions: [{ to: :issued_for_construction, name: "Approve" }] },
    { key: :issued_for_construction, name: "Issued for Construction", position: 3 }
  ]
)

seed_workflow(
  code: "as_built_capture",
  name: "As-Built Capture",
  stages: [
    { key: :draft, name: "Draft", position: 0, initial: true, required_role: "designer",
      transitions: [{ to: :verified, name: "Submit for Verification" }] },
    { key: :verified, name: "Verified", position: 1, required_role: "checker" }
  ]
)

# === Compliance strategies ===

seed_compliance_strategy(
  code: "simple_review",
  name: "Simple Review",
  steps: [
    { name: "Issued for Review", workflow_code: "simple_review" }
  ]
)

seed_compliance_strategy(
  code: "iso_19650",
  name: "ISO 19650",
  steps: [
    { name: "Suitable for Coordination", workflow_code: "coordination_check" },
    { name: "Suitable for Review and Comment", workflow_code: "simple_review" },
    { name: "Suitable for Stage Approval", workflow_code: "formal_approval" },
    { name: "Authorized and Accepted", workflow_code: "construction_issue" }
  ]
)

seed_compliance_strategy(
  code: "epc",
  name: "EPC Project",
  steps: [
    { name: "Issued for Review", workflow_code: "simple_review" },
    { name: "Issued for Approval", workflow_code: "formal_approval" },
    { name: "Issued for Construction", workflow_code: "construction_issue" },
    { name: "As-Built Record", workflow_code: "as_built_capture" }
  ]
)
