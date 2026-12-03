# frozen_string_literal: true

# An ordered sequence of milestones (ComplianceStrategySteps) a document
# must pass through, each governed by its own Workflow - the dimension a
# DocType alone can't provide, since different milestones in a document's
# life (e.g. "Issued for Design" vs "Issued for Construction") need
# different levels of rigor.
#
# Every project gets its own real, independently-editable rows copied
# from config/constants/compliance_strategy.yml at creation (see
# .install_standard_for_project and Project#after_create) - the same
# provisioning pattern Discipline already uses (config/constants/
# discipline.yml + Discipline.create_selected_for_project). A project's
# copy is its own from that point on, not a shared row other projects
# depend on - "a starting point... can trim their sails to suit."
class ComplianceStrategy < ApplicationRecord
  # === Mixins ===

  # === Constants ===

  # === Gem macros ===

  # === Attributes ===

  # === Associations ===
  belongs_to :project
  has_many :steps, -> { order(:position) }, class_name: "ComplianceStrategyStep", dependent: :destroy

  # === Scopes ===

  # === Validations ===
  validates :name, presence: true, length: { maximum: 50 }
  validates :code, presence: true, length: { maximum: 30 }, uniqueness: { scope: :project_id }

  # === Callbacks ===

  # === Class methods ===

  # The standard strategy registry (config/constants/compliance_strategy.yml),
  # keyed by code - mirrors Discipline.standard_options exactly.
  def self.standard_options
    return {} unless Constants.respond_to?(:compliance_strategies)
    Constants.compliance_strategies.to_h
  end

  # Installs every entry from the standard registry as real, project-owned
  # rows - no selection step (unlike Discipline.create_selected_for_project's
  # checkbox-at-creation UI): "trim to suit" means install everything, let
  # the project edit or delete afterward.
  #
  # A step whose workflow_code doesn't resolve to a seeded Workflow is
  # skipped rather than raising - most notably in the test database, which
  # is prepared from db/schema.rb and therefore never replays the data
  # seeded by migrations (see db/migrate/20261203100008_seed_simple_review_workflow.rb).
  # Every real project (migrated normally) has the seeded workflow and
  # gets the step as intended.
  def self.install_standard_for_project(project)
    return [] unless project.compliance_strategies.count == 0
    standard_options.filter_map do |code, attrs|
      strategy = create!(project: project, code: code.to_s, name: attrs[:name])
      Array(attrs[:steps]).each.with_index do |step_attrs, index|
        workflow = Workflow.find_by(code: step_attrs[:workflow_code].to_s)
        next if workflow.nil?
        strategy.steps.create!(name: step_attrs[:name], workflow: workflow, position: index)
      end
      strategy
    end
  end

  # === Public methods ===
  def label
    name
  end

  def long_label
    "#{project.label}: #{name}"
  end

  # This strategy's entry in the standard registry, if it has one - a
  # project-defined (or already-edited) strategy whose code isn't in
  # compliance_strategy.yml simply has none. Mirrors Discipline#registry_entry.
  def registry_entry
    self.class.standard_options[code&.to_sym]
  end

  # Once anything has actually used this strategy, it stops being safe to
  # edit in place - same "locked after first use" instinct already applied
  # to e.g. change management request serials.
  def locked_for_editing?
    DocType.exists?(compliance_strategy_id: id) ||
      Issue.exists?(compliance_strategy_step_id: steps.select(:id))
  end

  private

    # === Private methods ===
    def self.ransackable_attributes(auth_object = nil)
      [:code, :name, :created_at, :updated_at]
    end

    def self.ransackable_associations(auth_object = nil)
      [:project, :steps]
    end
end
