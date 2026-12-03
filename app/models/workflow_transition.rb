# frozen_string_literal: true

# The definition of one allowed move between two WorkflowStages of the
# same Workflow - fixed by the workflow, reusable across every issuable
# that goes through it. One instance of this definition being fired is
# recorded as a WorkflowTransitionEvent (who, when, optional comment).
class WorkflowTransition < ApplicationRecord
  # === Mixins ===

  # === Constants ===

  # === Gem macros ===

  # === Attributes ===

  # === Associations ===
  belongs_to :from_stage, class_name: "WorkflowStage"
  belongs_to :to_stage, class_name: "WorkflowStage"
  has_many :transition_events, class_name: "WorkflowTransitionEvent", dependent: :restrict_with_error

  # === Scopes ===

  # === Validations ===
  validates :name, presence: true, length: { maximum: 50 }
  validates :required_role, presence: true,
    inclusion: { in: ->(_record) { Role.valid_roles_for(Discipline) } }
  validate :stages_belong_to_the_same_workflow

  # === Callbacks ===

  # === Class methods ===

  # === Public methods ===
  def label
    name
  end

  private

    # === Private methods ===
    def stages_belong_to_the_same_workflow
      return if from_stage.nil? || to_stage.nil?
      errors.add(:to_stage, :invalid) unless from_stage.workflow_id == to_stage.workflow_id
    end

    def self.ransackable_attributes(auth_object = nil)
      [:name, :required_role, :comment_required]
    end

    def self.ransackable_associations(auth_object = nil)
      [:from_stage, :to_stage]
    end
end
