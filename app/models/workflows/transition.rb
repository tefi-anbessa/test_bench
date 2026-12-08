# frozen_string_literal: true

# The definition of one allowed move between two Workflows::Stages of the
# same Workflow - fixed by the workflow, reusable across every issuable
# that goes through it. One instance of this definition being fired is
# recorded as a Workflows::TransitionEvent (who, when, optional comment).
# Purely a labeled edge - who may fire it is entirely a property of the
# stage it leaves (Workflows::Stage#required_role), not of the
# transition itself.
class Workflows::Transition < ApplicationRecord
  # === Mixins ===

  # === Constants ===

  # === Gem macros ===

  # === Attributes ===

  # === Associations ===
  belongs_to :from_stage, class_name: "Workflows::Stage"
  belongs_to :to_stage, class_name: "Workflows::Stage"
  has_many :transition_events, class_name: "Workflows::TransitionEvent", dependent: :restrict_with_error

  # === Scopes ===

  # === Validations ===
  validates :name, presence: true, length: { maximum: 50 }
  validate :stages_belong_to_the_same_workflow

  # === Callbacks ===

  # === Class methods ===

  # === Public methods ===
  def label
    display_name
  end

  # See Workflow#display_name - same project-ownership gate, via the
  # workflow this transition's stages belong to.
  def display_name
    return name if code.blank? || from_stage.nil? || from_stage.workflow.nil? || from_stage.workflow.project_id.present?
    I18n.t("workflow.transition.name.#{code}", default: name)
  end

  private

    # === Private methods ===
    def stages_belong_to_the_same_workflow
      return if from_stage.nil? || to_stage.nil?
      errors.add(:to_stage, :invalid) unless from_stage.workflow_id == to_stage.workflow_id
    end

    def self.ransackable_attributes(auth_object = nil)
      [:name, :comment_required]
    end

    def self.ransackable_associations(auth_object = nil)
      [:from_stage, :to_stage]
    end
end
