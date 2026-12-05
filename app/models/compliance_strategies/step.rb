# frozen_string_literal: true

# One milestone in a ComplianceStrategy's sequence, naming the Workflow
# that governs reaching it (e.g. "Issued for Review" -> the "Simple
# Review" workflow). The workflow itself is shared/global by default -
# see #workflow_for for how a project resolves its own bespoke version
# of it, if one exists.
class ComplianceStrategies::Step < ApplicationRecord
  # === Mixins ===

  # === Constants ===

  # === Gem macros ===

  # === Attributes ===

  # === Associations ===
  belongs_to :compliance_strategy
  belongs_to :workflow

  # === Scopes ===

  # === Validations ===
  validates :name, presence: true, length: { maximum: 50 }
  validates :position, presence: true, uniqueness: { scope: :compliance_strategy_id }

  # === Callbacks ===

  # === Class methods ===

  # === Public methods ===
  def label
    name
  end

  # Resolves to project's own cloned/bespoke Workflow for this
  # milestone's code if one exists (see Workflow#clone_for), else falls
  # back to the shared standard. This is the hook point for project
  # customization - this strategy and its steps never change; only
  # which concrete Workflow a given project resolves to, by matching
  # code.
  def workflow_for(project)
    Workflow.find_by(code: workflow.code, project: project) || workflow
  end

  private

    # === Private methods ===
    def self.ransackable_attributes(auth_object = nil)
      [:name, :position]
    end

    def self.ransackable_associations(auth_object = nil)
      [:compliance_strategy, :workflow]
    end
end
