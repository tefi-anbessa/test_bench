# frozen_string_literal: true

# Lets a model declare that its own creation completes a transition on
# some other (parent) issuable, instead of that transition updating
# current_stage via the ordinary POST path
# (WorkflowTransitionActions#perform_transition) - see
# WorkflowProgressable#workflow_action for the complementary half (where
# firing that transition navigates to, on the parent's own side).
#
# Declared on the model being created, not the parent - the parent
# (Workflows::Transition, Workflows::Stage) stays completely ignorant of
# which models, if any, complete its transitions this way.
#
# A genuine after_create callback, not a bespoke controller hook
# (contrast the old ProposalsController#after_create_hook this
# replaced): if logging the event or advancing the parent's stage
# fails, Rails rolls the whole transaction back, this record's own
# insert included - the same atomicity
# WorkflowTransitionActions#perform_transition already gets from its
# own explicit transaction, here for free from the callback's place
# inside ActiveRecord's save. Also means this fires for every path that
# creates the record, not just the one controller action that happened
# to call a hook - plain `Proposal.create!` in a console or a future
# importer completes the transition too.
module CompletesParentTransition
  extend ActiveSupport::Concern

  class_methods do
    # association: the belongs_to name on self pointing at the parent
    # issuable (e.g. :request, :proposal). code: the transition code
    # (Workflows::Transition#code) on the parent's current stage that
    # this creation satisfies.
    def completes_parent_transition(association, code:)
      after_create do
        parent = public_send(association)
        transition = parent&.current_stage&.transitions&.find_by(code: code)
        next if transition.nil?
        parent.transition_events.create!(transition: transition, user: Current.user)
        parent.update!(current_stage: transition.to_stage)
      end
    end
  end
end
