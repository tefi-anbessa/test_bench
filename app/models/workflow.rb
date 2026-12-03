# frozen_string_literal: true

# A workflow defines a graph of stages and the transitions available from
# each one - the state machine itself, as data rather than a gem (state
# machine gems were evaluated and found too rigid for this app's needs).
# A workflow with no project is a shared, built-in definition; one with a
# project is specific to it. See WorkflowStage/WorkflowTransition for the
# graph itself, and ComplianceStrategyStep for how a workflow gets tied to
# a document milestone.
class Workflow < ApplicationRecord
  # === Mixins ===

  # === Constants ===

  # === Gem macros ===

  # === Attributes ===

  # === Associations ===
  belongs_to :project, optional: true
  has_many :stages, class_name: "WorkflowStage", dependent: :destroy
  has_many :compliance_strategy_steps, dependent: :restrict_with_error

  # === Scopes ===

  # === Validations ===
  validates :name, presence: true, length: { maximum: 50 }
  validates :code, presence: true, length: { maximum: 30 }, uniqueness: true

  # === Callbacks ===

  # === Class methods ===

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

  private

    # === Private methods ===
    def self.ransackable_attributes(auth_object = nil)
      [:name, :code, :created_at, :updated_at]
    end

    def self.ransackable_associations(auth_object = nil)
      [:project, :stages]
    end
end
