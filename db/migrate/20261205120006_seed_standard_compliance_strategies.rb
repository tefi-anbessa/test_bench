# Seeds the standard catalog (config/constants/compliance_strategy.yml) as
# global rows, now that ComplianceStrategy is no longer installed per
# project. Skips any code that already exists - on a database that ran
# the old per-project install, 20261205120004 already consolidated it
# down to one row per code; on a fresh database, this creates it fresh.
class SeedStandardComplianceStrategies < ActiveRecord::Migration[8.0]
  def up
    ComplianceStrategy.standard_options.each do |code, attrs|
      next if ComplianceStrategy.exists?(code: code.to_s)
      strategy = ComplianceStrategy.create!(code: code.to_s, name: attrs[:name])
      Array(attrs[:steps]).each.with_index do |step_attrs, index|
        workflow = Workflow.find_by(code: step_attrs[:workflow_code].to_s, project: nil)
        next if workflow.nil?
        strategy.steps.create!(name: step_attrs[:name], workflow: workflow, position: index)
      end
    end
  end

  def down
    # Intentionally left in place.
  end
end
