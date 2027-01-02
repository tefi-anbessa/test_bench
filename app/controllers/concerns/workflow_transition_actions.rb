# frozen_string_literal: true

# Shared #perform_transition action for ChangeManagement::Proposal/Order
# (see .claude/plans/change-management-engine.md) - shaped like
# IssuesController#perform_transition, minus every file/DataSnapshot
# branch, since neither model has a file/data-snapshot concept at all.
# Deliberately not shared with IssuesController itself - see the plan's
# own reasoning for why Issue keeps its own version.
module WorkflowTransitionActions
  extend ActiveSupport::Concern

  included do
    # A distinctly-named wrapper, not `before_action :set_resource,
    # only: [:perform_transition]` directly - Rails' callback chain
    # deduplicates by filter *name*, so registering :set_resource a
    # second time here would silently replace (not add to)
    # NestedResourcesController's own broader registration
    # (only: [:show, :edit, :update, :destroy, ...]), leaving @resource
    # nil for every one of those actions instead.
    before_action :set_resource_for_transition, only: [:perform_transition]
  end

  # POST /resources/1/transitions/1
  def perform_transition
    @transition = @resource.current_stage&.transitions&.find_by(id: params[:transition_id])
    raise ApplicationController::ConflictError, :out_of_scope if @transition.nil?

    # Not a plain `authorize [@resource, @transition], ...` call - see
    # IssuesController#perform_transition's own comment on why
    # policy_for (which doesn't raise) is used instead, keeping the
    # record handed to Pundit on failure as the plain @resource.
    unless policy_for([@resource, @transition], Workflows::TransitionPolicy).perform?
      raise Pundit::NotAuthorizedError.new(query: :perform?, record: @resource, policy: Workflows::TransitionPolicy)
    end

    event = @resource.transition_events.build(
      transition: @transition,
      user: current_user,
      comment: params[:comment]
    )
    success =
      begin
        ActiveRecord::Base.transaction do
          event.save && @resource.update!(current_stage: @transition.to_stage)
        end
      rescue ActiveRecord::RecordInvalid
        false
      end

    if success
      flash[:success] = t('flash.transition.notice', transition: @transition.display_name)
    elsif event.errors[:comment].any?
      flash[:alert] = t('flash.transition.alert_missing_comment', transition: @transition.display_name)
    else
      flash[:alert] = t('flash.transition.alert', transition: @transition.display_name)
    end
    redirect_to @resource
  end

  private

    def set_resource_for_transition
      set_resource
    end
end
