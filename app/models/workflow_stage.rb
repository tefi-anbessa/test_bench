# frozen_string_literal: true

# One node in a Workflow's graph. A stage defines its own outgoing
# transitions (see WorkflowTransition) - full graph flexibility is a
# deliberate choice over a simple forward/backward list, so e.g.
# "approving" can transition to more than one place.
class WorkflowStage < ApplicationRecord
  # === Mixins ===

  # === Constants ===

  # === Gem macros ===

  # === Attributes ===

  # === Associations ===
  belongs_to :workflow
  has_many :transitions, class_name: "WorkflowTransition", foreign_key: :from_stage_id, dependent: :destroy
  has_many :incoming_transitions, class_name: "WorkflowTransition", foreign_key: :to_stage_id, dependent: :restrict_with_error

  # === Scopes ===

  # === Validations ===
  validates :name, presence: true, length: { maximum: 50 }
  validate :only_one_initial_stage_per_workflow

  # === Callbacks ===

  # === Class methods ===

  # === Public methods ===
  def label
    name
  end

  private

    # === Private methods ===

    # Every workflow needs exactly one unambiguous starting point for a
    # new issuable - see Issue#set_initial_stage.
    def only_one_initial_stage_per_workflow
      return unless initial?
      return if workflow.nil?
      others = workflow.stages.where(initial: true).where.not(id: id)
      errors.add(:initial, :taken) if others.exists?
    end

    def self.ransackable_attributes(auth_object = nil)
      [:name, :position, :initial]
    end

    def self.ransackable_associations(auth_object = nil)
      [:workflow, :transitions]
    end
end
