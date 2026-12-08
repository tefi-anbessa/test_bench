# A Workflow isn't necessarily project-scoped (a standard/global one can
# apply to many projects, or none yet), so pinning a stage to one
# specific project's Discipline *row* made no sense - that row belongs
# to exactly one project. Replaced with the same code-based indirection
# Workflow#code/ComplianceStrategy#code already use: the stage names a
# standard discipline *code* (from config/constants/discipline.yml, the
# same registry Discipline.standard_options reads), resolved to a real
# Discipline only when actually needed for a specific project (see
# Workflows::Stage#discipline_for).
class ReplaceWorkflowStageDisciplineWithCode < ActiveRecord::Migration[8.0]
  def up
    add_column :workflow_stages, :discipline_code, :string

    execute <<~SQL
      UPDATE workflow_stages
      SET discipline_code = disciplines.code
      FROM disciplines
      WHERE workflow_stages.discipline_id = disciplines.id
    SQL

    remove_reference :workflow_stages, :discipline, foreign_key: true
  end

  def down
    add_reference :workflow_stages, :discipline, foreign_key: true
    # Not reversible exactly - a discipline_code doesn't name one specific
    # project's Discipline row, so there's no single discipline_id to
    # restore it to. Left blank on rollback.
    remove_column :workflow_stages, :discipline_code, :string
  end
end
