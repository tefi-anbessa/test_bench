# frozen_string_literal: true

# An ordered sequence of milestones (ComplianceStrategies::Steps) a
# document must pass through, each governed by its own Workflow - the
# dimension a DocType alone can't provide, since different milestones in
# a document's life (e.g. "Issued for Design" vs "Issued for Construction")
# need different levels of rigor.
#
# A global, project-optional system resource - like Workflow/SourceFormat,
# not a row copied into every project like Discipline. This represents
# standard practice (ISO 19650's suitability-code system, and ordinary
# PLM/QMS workflow-template libraries, both keep this kind of definition
# as one shared thing), so letting every project fork its own copy would
# undermine the point of calling it a standard. What a strategy applies
# to is a DocType-level fact (what kind of document this is) - see
# DocType#compliance_strategy - not a project-level one. A project needing
# a bespoke *workflow* for one of this strategy's steps clones the step's
# standard Workflow instead (see Workflow#clone_for/ComplianceStrategies::
# Step#workflow_for) - the strategy itself and its steps never change.
#
# ComplianceStrategies::Step is namespaced under the bare ComplianceStrategies
# module, not under this class - see app/models/compliance_strategies.rb.
class ComplianceStrategy < ApplicationRecord
  # === Mixins ===

  # === Constants ===

  # === Gem macros ===

  # === Attributes ===

  # === Associations ===
  has_many :steps, -> { order(:position) }, class_name: "ComplianceStrategies::Step", dependent: :destroy

  # === Scopes ===

  # === Validations ===
  validates :name, presence: true, length: { maximum: 50 }
  validates :code, presence: true, length: { maximum: 30 }, uniqueness: true

  # === Callbacks ===

  # === Class methods ===

  # The standard strategy registry (config/constants/compliance_strategy.yml),
  # keyed by code - mirrors Discipline.standard_options exactly. Used to
  # seed the one shared row per entry (see
  # db/migrate/20261205120006_seed_standard_compliance_strategies.rb), not
  # to install a copy per project.
  def self.standard_options
    return {} unless Constants.respond_to?(:compliance_strategies)
    Constants.compliance_strategies.to_h
  end

  def self.required_role
    :data_controller
  end

  def self.navigator_order_sql
    "compliance_strategies.name ASC, compliance_strategies.code ASC"
  end

  # === Public methods ===
  def label
    name
  end

  def long_label
    name
  end

  # This strategy's entry in the standard registry, if it has one - a
  # custom (or already-edited) strategy whose code isn't in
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
      [:steps]
    end
end
