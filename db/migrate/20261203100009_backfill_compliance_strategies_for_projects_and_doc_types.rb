# Retrofits every project and doc_type that predates ComplianceStrategy:
# installs the standard strategy set (same as a new project's own
# after_create callback would) into each existing project, then points
# every existing doc_type at its own project's "simple_review" strategy.
class BackfillComplianceStrategiesForProjectsAndDocTypes < ActiveRecord::Migration[8.0]
  def up
    # Inlined rather than calling a model method - ComplianceStrategy.
    # install_standard_for_project existed when this migration first ran,
    # but was removed once ComplianceStrategy stopped being copied per
    # project (see 20261205120004_consolidate_duplicate_compliance_strategies.rb).
    # This keeps the migration correct on a full fresh replay, independent
    # of what the model API looks like by then.
    Project.find_each do |project|
      next if ComplianceStrategy.where(project_id: project.id).exists?
      ComplianceStrategy.standard_options.each do |code, attrs|
        strategy = ComplianceStrategy.new(project_id: project.id, code: code.to_s, name: attrs[:name])
        # Deliberately skips validation - ComplianceStrategy#code is
        # uniqueness-validated globally by the time this migration might
        # be replayed, but this step is reconstructing the old per-project
        # behavior (one row per project, same code), which the current
        # model would otherwise refuse to create at all.
        strategy.save!(validate: false)
        Array(attrs[:steps]).each.with_index do |step_attrs, index|
          workflow = Workflow.find_by(code: step_attrs[:workflow_code].to_s, project: nil)
          next if workflow.nil?
          strategy.steps.create!(name: step_attrs[:name], workflow: workflow, position: index)
        end
      end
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
