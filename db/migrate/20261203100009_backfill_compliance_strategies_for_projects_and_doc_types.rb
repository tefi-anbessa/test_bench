# Retrofits every project and doc_type that predates ComplianceStrategy:
# installs the standard strategy set (same as a new project's own
# after_create callback would) into each existing project, then points
# every existing doc_type at its own project's "simple_review" strategy.
class BackfillComplianceStrategiesForProjectsAndDocTypes < ActiveRecord::Migration[8.0]
  def up
    Project.find_each do |project|
      ComplianceStrategy.install_standard_for_project(project)
    end

    strategy_by_project_id = ComplianceStrategy.where(code: "simple_review").index_by(&:project_id)
    DocType.where(compliance_strategy_id: nil).find_each do |doc_type|
      strategy = strategy_by_project_id[doc_type.discipline.project_id]
      doc_type.update_column(:compliance_strategy_id, strategy.id) if strategy
    end
  end

  def down
    # Intentionally left in place - installed strategies and backfilled
    # doc_types aren't worth tearing back out on rollback.
  end
end
