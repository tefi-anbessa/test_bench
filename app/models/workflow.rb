# frozen_string_literal: true

# A workflow defines a graph of stages and the transitions available from
# each one - the state machine itself, as data rather than a gem (state
# machine gems were evaluated and found too rigid for this app's needs).
# A workflow with no project is a shared, built-in definition; one with a
# project is specific to it - see #clone_for. See Workflows::Stage/
# Workflows::Transition for the graph itself (namespaced under the bare
# Workflows module, not under this class - see app/models/workflows.rb),
# and ComplianceStrategies::Step for how a workflow gets tied to a
# document milestone.
class Workflow < ApplicationRecord
  # === Mixins ===

  # === Constants ===

  # === Gem macros ===

  # === Attributes ===

  # === Associations ===
  belongs_to :project, optional: true
  has_many :stages, class_name: "Workflows::Stage", dependent: :destroy
  has_many :compliance_strategy_steps, class_name: "ComplianceStrategies::Step", dependent: :restrict_with_error

  # === Scopes ===

  # === Validations ===
  validates :name, presence: true, length: { maximum: 50 }
  # Scoped to project, not global - #clone_for deliberately creates a
  # second row sharing the same code under a different project, resolved
  # later by (code, project) in ComplianceStrategies::Step#workflow_for.
  # See db/migrate/20261205120007_scope_workflow_code_uniqueness_to_project.rb
  # for the matching DB-level index (plus the separate partial index that
  # still enforces only one *global*, project-less row per code).
  validates :code, presence: true, length: { maximum: 30 }, uniqueness: { scope: :project_id }

  # === Callbacks ===

  # === Class methods ===
  def self.required_role
    :data_controller
  end

  def self.navigator_order_sql
    "workflows.name ASC, workflows.code ASC"
  end

  # === Public methods ===
  def label
    name
  end

  def long_label
    name
  end

  def initial_stage
    stages.find_by(initial: true)
  end

  # Deep-copies this workflow's stages and transitions into a new,
  # project-owned Workflow with the same code - the "bespoke, but seeded
  # from a standard" mechanism: a project needing a custom graph clones the
  # standard one and edits its own copy freely from there, without the
  # ComplianceStrategy that points at it ever needing to change (see
  # ComplianceStrategies::Step#workflow_for).
  def clone_for(project)
    copy = self.class.create!(project: project, name: name, code: code)
    stage_copies = stages.each_with_object({}) do |stage, memo|
      memo[stage.id] = copy.stages.create!(
        name: stage.name,
        position: stage.position,
        initial: stage.initial,
        required_role: stage.required_role,
        discipline_code: stage.discipline_code
      )
    end
    stages.each do |stage|
      stage.transitions.each do |transition|
        Workflows::Transition.create!(
          from_stage: stage_copies.fetch(stage.id),
          to_stage: stage_copies.fetch(transition.to_stage_id),
          name: transition.name,
          comment_required: transition.comment_required
        )
      end
    end
    copy
  end

  private

    # === Private methods ===
    def self.ransackable_attributes(auth_object = nil)
      [:name, :code, :created_at, :updated_at]
    end

    def self.ransackable_associations(auth_object = nil)
      [:project, :stages]
    end
end
