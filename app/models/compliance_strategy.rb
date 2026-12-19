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
# DocType#compliance_strategy - not a project-level one. A specific Issue
# needing a bespoke *workflow* for one of this strategy's steps overrides
# it on itself (see Workflow#clone_for/Issue#effective_workflow) - the
# strategy itself and its steps never change.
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

  def self.required_role
    :data_controller
  end

  def self.navigator_order_sql
    "compliance_strategies.name ASC, compliance_strategies.code ASC"
  end

  # === Public methods ===
  def label
    display_name
  end

  def long_label
    display_name
  end

  # The name to display for this strategy, in the viewer's current
  # locale. Unlike Workflow, there's no project-owned tier to gate on -
  # ComplianceStrategy is always the shared global catalog (see the class
  # comment) - so this simply translates whenever a key exists for this
  # code, falling back to the stored name for a custom, non-catalog entry
  # (one an admin created with a code outside the seeded set).
  def display_name
    return name if code.blank?
    I18n.t("compliance_strategy.name.#{code}", default: name)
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
      ["code", "name", "created_at", "updated_at"]
    end

    def self.ransackable_associations(auth_object = nil)
      ["steps"]
    end
end
