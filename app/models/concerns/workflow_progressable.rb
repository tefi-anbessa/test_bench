# frozen_string_literal: true

# Gives ChangeManagement::Proposal/Order direct, required stage/transition
# progression through a real Workflow (see
# .claude/plans/change-management-engine.md) - reusing Workflow/
# Workflows::Stage/Workflows::Transition/Workflows::TransitionEvent
# exactly as they stand, with no ComplianceStrategy/Step layer (neither
# model accumulates multiple milestones the way a Document's many Issues
# do - a single Proposal or Order has just the one lifecycle).
#
# Deliberately not shared with Issue, despite the surface similarity -
# Issue's #workflow is an optional *override* of a milestone-derived
# default (see Issue#effective_workflow), where here #workflow is the
# only workflow there is to pick, required from the start. Forcing both
# into one concern would mean compromising one side's semantics for the
# other's.
module WorkflowProgressable
  extend ActiveSupport::Concern

  included do
    belongs_to :workflow
    belongs_to :current_stage, class_name: "Workflows::Stage", optional: true
    has_many :transition_events, as: :issuable, class_name: "Workflows::TransitionEvent"

    validate :workflow_belongs_to_own_project
    before_validation :set_initial_stage
  end

  class_methods do
    # Declares that firing the transition with this #code navigates to
    # the path the block builds, instead of the ordinary POST-and-
    # update-current_stage behavior every transition gets by default
    # (WorkflowTransitionActions#perform_transition) - same shape as a
    # plain state-machine gem's event callback: the graph (stages/
    # transitions) stays data, but what a specific one *does* beyond
    # the default is ordinary Ruby, keyed by the transition's own
    # #code rather than a property stored on Workflows::Transition
    # itself. The block receives the issuable instance firing it. See
    # ChangeManagement::Request's own use, and
    # CompletesParentTransition for the complementary half - how the
    # transition actually completes once the resource that path leads
    # to is really created.
    def workflow_action(code, &block)
      workflow_actions[code.to_s] = block
    end

    # A plain class-instance-variable Hash, not class_attribute -
    # deliberately never inherited: each concrete issuable
    # (Request/Proposal/Order) declares its own, and none of them
    # subclass each other.
    def workflow_actions
      @workflow_actions ||= {}
    end
  end

  # True once this record has reached a terminal stage - nobody can
  # transition it any further (see Issue#workflow_complete? - same idiom).
  def workflow_complete?
    current_stage.present? && current_stage.terminal?
  end

  # The path to navigate to instead of firing this transition via POST,
  # if its #code has a registered #workflow_action - nil (the default)
  # for an ordinary transition. See
  # app/views/change_management/shared/_transitions.html.erb, the one
  # caller.
  def creates_resource_path(transition)
    action = self.class.workflow_actions[transition.code]
    action&.call(self)
  end

  private

    def set_initial_stage
      return if workflow.blank? || current_stage.present?
      self.current_stage = workflow.initial_stage
    end

    # The chosen workflow must belong to this record's own project (or be
    # global) - a data_controller/project_admin can only pick a workflow
    # their own project owns, never another project's private clone. Same
    # idiom as Issue#workflow_belongs_to_own_project.
    def workflow_belongs_to_own_project
      return if workflow.blank?
      return if workflow.project.nil? || workflow.project == project
      errors.add(:workflow_id, I18n.t("activerecord.errors.custom.cross_scope_reference",
        scope_name: Project.model_name.human))
    end
end
