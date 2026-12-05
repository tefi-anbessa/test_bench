# frozen_string_literal: true

# One node in a Workflow's graph. A stage defines its own outgoing
# transitions (see Workflows::Transition) - full graph flexibility is a
# deliberate choice over a simple forward/backward list, so e.g.
# "approving" can transition to more than one place.
#
# required_role names who's responsible for leaving this stage - every
# transition out of it shares that one decision-maker, rather than each
# transition separately naming a (possibly different) role. A stage
# with no outgoing transitions (e.g. a terminal "Approved" stage) has
# nobody left to authorize, so required_role is allowed to stay blank.
#
# discipline pins required_role to a specific discipline's role-holders,
# independent of whichever discipline the issuable itself belongs to -
# needed for a stage that isn't about the issuable's own discipline at
# all (e.g. a cross-discipline interface sign-off). Blank means "the
# issuable's own discipline" - see Workflows::TransitionPolicy.
class Workflows::Stage < ApplicationRecord
  # === Mixins ===

  # === Constants ===

  # === Gem macros ===

  # === Attributes ===

  # === Associations ===
  belongs_to :workflow
  belongs_to :discipline, optional: true
  has_many :transitions, class_name: "Workflows::Transition", foreign_key: :from_stage_id, dependent: :destroy
  has_many :incoming_transitions, class_name: "Workflows::Transition", foreign_key: :to_stage_id, dependent: :restrict_with_error

  # === Scopes ===

  # === Validations ===
  validates :name, presence: true, length: { maximum: 50 }
  validates :required_role, inclusion: { in: ->(_record) { Role.valid_roles_for(Discipline) } }, allow_nil: true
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
      [:name, :position, :initial, :required_role]
    end

    def self.ransackable_associations(auth_object = nil)
      [:workflow, :transitions, :discipline]
    end
end
