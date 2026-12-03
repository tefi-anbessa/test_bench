# Seeds the one built-in Workflow this app ships with - see
# config/constants/compliance_strategy.yml's "simple_review" entry, which
# references this workflow by its code.
class SeedSimpleReviewWorkflow < ActiveRecord::Migration[8.0]
  def up
    workflow = Workflow.create!(name: "Simple Review", code: "simple_review", project: nil)
    draft     = workflow.stages.create!(name: "Draft",     position: 0, initial: true)
    checking  = workflow.stages.create!(name: "Checking",  position: 1)
    approved  = workflow.stages.create!(name: "Approved",  position: 2)

    WorkflowTransition.create!(from_stage: draft,    to_stage: checking, name: "Submit for Checking", required_role: "designer")
    WorkflowTransition.create!(from_stage: checking, to_stage: approved, name: "Approve",              required_role: "checker")
    WorkflowTransition.create!(from_stage: checking, to_stage: draft,    name: "Reject",               required_role: "checker", comment_required: true)
  end

  def down
    Workflow.find_by(code: "simple_review")&.destroy
  end
end
