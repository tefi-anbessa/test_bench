class AddComplianceStrategyStepAndCurrentStageToIssues < ActiveRecord::Migration[8.0]
  def change
    add_reference :issues, :compliance_strategy_step, null: true, foreign_key: true
    add_reference :issues, :current_stage, null: true, foreign_key: { to_table: :workflow_stages }
  end
end
