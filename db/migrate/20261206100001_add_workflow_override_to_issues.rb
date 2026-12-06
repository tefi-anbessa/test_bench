# An issue's workflow is normally resolved from its milestone
# (compliance_strategy_step.workflow) - this column lets one specific
# issue use a different, project-owned Workflow instead, without that
# choice affecting any other issue, doc_type, or project. See
# Issue#effective_workflow and .claude/plans/workflow-engine.md for why
# the override lives here rather than anywhere shared in the catalog
# chain.
class AddWorkflowOverrideToIssues < ActiveRecord::Migration[8.0]
  def change
    add_reference :issues, :workflow, null: true, foreign_key: true
  end
end
