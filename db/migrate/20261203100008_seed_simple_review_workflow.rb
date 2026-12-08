# Seeds the one built-in Workflow this app ships with - see
# config/constants/compliance_strategy.yml's "simple_review" entry, which
# references this workflow by its code.
class SeedSimpleReviewWorkflow < ActiveRecord::Migration[8.0]
  def up
    workflow = Workflow.create!(name: "Simple Review", code: "simple_review", project: nil)
    draft     = workflow.stages.create!(name: "Draft",     position: 0, initial: true)
    checking  = workflow.stages.create!(name: "Checking",  position: 1)
    approved  = workflow.stages.create!(name: "Approved",  position: 2)

    # required_role is passed here (not on the stages) because, at this
    # point in migration history, workflow_transitions.required_role is
    # still the NOT NULL column it was created with - workflow_stages
    # doesn't get its own required_role until 20261205120001, and
    # 20261205120002 backfills it from here. On the database this
    # actually ran against (back when this migration first ran), that
    # backfill is what moved these values onto the stages; on a full
    # fresh replay, the same two migrations do it in the same order.
    Workflows::Transition.create!(from_stage: draft,    to_stage: checking, name: "Submit for Checking", required_role: "designer")
    Workflows::Transition.create!(from_stage: checking, to_stage: approved, name: "Approve",              required_role: "checker")
    Workflows::Transition.create!(from_stage: checking, to_stage: draft,    name: "Reject",               required_role: "checker", comment_required: true)
  end

  def down
    Workflow.find_by(code: "simple_review", project: nil)&.destroy
  end
end
