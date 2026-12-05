# ComplianceStrategy stopped being copied into every project in this
# revision (see docs around ComplianceStrategy#table_name_prefix), but
# 20261203100009_backfill_compliance_strategies_for_projects_and_doc_types.rb
# already installed one project-owned row per existing Project for every
# entry in compliance_strategy.yml - so any database that's run that
# migration now has several rows sharing the same code (one per project)
# where exactly one should remain. This collapses each such group down to
# its oldest row, reparenting the DocTypes and Issues that reference the
# rows being removed (and their steps) before deleting them.
#
# A fresh database that never ran the old per-project install has no
# duplicates - this is then a no-op, and
# 20261205120006_seed_standard_compliance_strategies.rb seeds the one
# shared row directly.
class ConsolidateDuplicateComplianceStrategies < ActiveRecord::Migration[8.0]
  def up
    ComplianceStrategy.group(:code).having("count(*) > 1").count.each_key do |code|
      strategies = ComplianceStrategy.where(code: code).order(:id).to_a
      canonical = strategies.shift
      strategies.each do |duplicate|
        duplicate.steps.each do |dup_step|
          canonical_step = canonical.steps.find_by(position: dup_step.position) ||
            canonical.steps.create!(name: dup_step.name, workflow: dup_step.workflow, position: dup_step.position)
          Issue.where(compliance_strategy_step_id: dup_step.id)
            .update_all(compliance_strategy_step_id: canonical_step.id)
        end
        DocType.where(compliance_strategy_id: duplicate.id).update_all(compliance_strategy_id: canonical.id)
        duplicate.destroy
      end
    end
  end

  def down
    # Intentionally left in place - collapsing duplicate per-project rows
    # back down to one shared row isn't worth reversing.
  end
end
