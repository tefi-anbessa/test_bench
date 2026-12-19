# frozen_string_literal: true

# One milestone in a ComplianceStrategy's sequence, naming the Workflow
# that governs reaching it (e.g. "Issued for Review" -> the "Simple
# Review" workflow). This is always the standard/shared workflow for that
# milestone - a specific Issue may instead run a different, project-owned
# Workflow, but that's an override recorded on the Issue itself, not
# anything resolved from here. See Issue#effective_workflow.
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
    display_name
  end

  # See ComplianceStrategy#display_name - no project-owned tier to gate
  # on, so this simply translates whenever a key exists for this step's
  # code, falling back to the stored name otherwise.
  def display_name
    return name if code.blank?
    I18n.t("compliance_strategy.step.name.#{code}", default: name)
  end

  private

    # === Private methods ===
    def self.ransackable_attributes(auth_object = nil)
      ["name", "position"]
    end

    def self.ransackable_associations(auth_object = nil)
      ["compliance_strategy", "workflow"]
    end
end
