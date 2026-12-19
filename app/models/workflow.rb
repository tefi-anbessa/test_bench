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
  belongs_to :cloned_from, class_name: "Workflow", optional: true
  has_many :clones, class_name: "Workflow", foreign_key: :cloned_from_id, inverse_of: :cloned_from
  has_many :stages, class_name: "Workflows::Stage", dependent: :destroy
  has_many :compliance_strategy_steps, class_name: "ComplianceStrategies::Step", dependent: :restrict_with_error

  # === Scopes ===

  # === Validations ===
  validates :name, presence: true, length: { maximum: 50 }
  # Scoped to project, not global - #clone_for creates a project-owned row
  # that may freely share a code with any other workflow (its own code is
  # purely a human-facing label, no longer used to resolve anything - see
  # Issue#effective_workflow). See
  # db/migrate/20261205120007_scope_workflow_code_uniqueness_to_project.rb
  # for the matching DB-level index (plus the separate partial index that
  # still enforces only one *global*, project-less row per code).
  validates :code, presence: true, length: { maximum: 30 }, uniqueness: { scope: :project_id }
  # Every project-owned workflow exists because of a documented variance -
  # there's no other reason to have one. Not required for the shared,
  # project-less rows.
  validates :variant_reason, presence: true, length: { maximum: 200 }, if: -> { project_id.present? }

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
    display_name
  end

  def long_label
    display_name
  end

  # The name to display for this workflow, in the viewer's current locale.
  # Only the shared/global catalog (project_id nil) is translated - a
  # project's own clone (see #clone_for) is that project's own data from
  # the moment it exists, so it always shows its literal stored name, even
  # unedited. Mirrors Discipline#display_name's "custom content is not
  # translated" rule, using project-ownership instead of a name-vs-registry
  # comparison since this model actually distinguishes the two tiers.
  def display_name
    return name if project_id.present? || code.blank?
    I18n.t("workflow.name.#{code}", default: name)
  end

  def initial_stage
    stages.find_by(initial: true)
  end

  # Deep-copies this workflow's stages and transitions into a new,
  # project-owned Workflow - the "bespoke, but seeded from a standard"
  # mechanism: a project needing a custom graph clones the standard one and
  # edits its own copy freely from there. The clone is just added to the
  # project's catalog - nothing resolves to it automatically; it only takes
  # effect where a data_controller/project_admin explicitly picks it as a
  # specific Issue's workflow override (see Issue#effective_workflow).
  # code/variant_reason are supplied by the caller (the admin form), not
  # computed here - see #suggested_variant_code for the form's default.
  def clone_for(project, code:, variant_reason:)
    copy = self.class.new(
      project: project, name: name, code: code,
      cloned_from: self, variant_reason: variant_reason
    )
    return copy unless copy.save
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

  # A default suggestion for the clone_to_project form's code field -
  # editable before save, still validated unique within the project. Not
  # used for anything else; code plays no role in resolution any more.
  def suggested_variant_code(project)
    n = project.workflows.where(cloned_from: self).count + 1
    "#{code}_variant_#{n}"
  end

  private

    # === Private methods ===
    def self.ransackable_attributes(auth_object = nil)
      ["name", "code", "created_at", "updated_at"]
    end

    def self.ransackable_associations(auth_object = nil)
      ["project", "stages"]
    end
end
