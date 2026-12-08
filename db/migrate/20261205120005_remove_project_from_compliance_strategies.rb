# ComplianceStrategy is a global, project-optional system resource (like
# Workflow/SourceFormat), not data copied into every project - see
# app/models/compliance_strategy.rb. Run
# 20261205120004_consolidate_duplicate_compliance_strategies.rb first on
# any database that already has per-project rows.
class RemoveProjectFromComplianceStrategies < ActiveRecord::Migration[8.0]
  def up
    remove_index :compliance_strategies, column: [:project_id, :code]
    remove_reference :compliance_strategies, :project, foreign_key: true
    add_index :compliance_strategies, :code, unique: true
  end

  def down
    add_reference :compliance_strategies, :project, foreign_key: true
    remove_index :compliance_strategies, :code
    add_index :compliance_strategies, [:project_id, :code], unique: true
  end
end
