# frozen_string_literal: true
module ChangeManagement
  class ProposalsController < ApplicationController
    include NestedResourcesController
    include WorkflowTransitionActions

    # Intentionally narrows NestedResourcesController's own broader
    # registration (which also lists :show_version/:restore_version,
    # expected since every other consumer implements them via
    # Versionable) - Proposal has no revision-browsing UI at all (see
    # .claude/plans/change-management-engine.md), and Rails 7.1+ raises
    # if a before_action's only: list names an action the controller
    # doesn't define.
    before_action :set_resource, only: [:show, :edit, :update, :destroy]

    # GET /resource or /resource.json
    def index
      index_resource
    end

    # GET /resources/1 or /resources/1.json
    def show
      # Same as NestedResourcesController#show_resource, minus
      # @versions = @resource.version_history - Proposal doesn't include
      # PaperTrailHistory (no revision-browsing UI here), plus
      # @available_transitions, same pattern as IssuesController#show.
      authorize @resource, :show?
      instance_variable_set(resource_var_name, @resource)
      @neighbours = Navigator.new(scope: @scope, record: @resource).neighbours
      @available_transitions = Array(@resource.current_stage&.transitions).select do |transition|
        policy_for([@resource, transition], Workflows::TransitionPolicy).perform?
      end
      set_swatch
    end

    # GET /resources/new
    def new
      new_resource
    end

    # POST /resources or /resources.json
    def create
      create_resource
    end

    # GET /resources/1/edit
    def edit
      edit_resource
    end

    # PATCH/PUT /resources/1 or /resources/1.json
    def update
      update_resource
    end

    # DELETE /resources/1 or /resources/1.json
    def destroy
      destroy_resource
    end

    private

      def setup_additional_form_data
        # Include setup for form variables such as select fields.
        # No @requests - request_id is never a choice on this form (see
        # the form partial's own comment), always prefilled and readonly.
        @disciplines = policy_scope(Discipline)
        @workflows = Proposal.workflow_candidates(current_project)
        @documents = policy_scope(Document).order(:doc_number)
      end

      # Honors the request_id query param a "Convert to Proposal" link
      # (ChangeManagement::Request#show) passes - NestedResourcesController's
      # own #new_resource/#create_resource build @resource with a plain
      # .build(), with no attributes, so without this the link's
      # request_id would otherwise be silently dropped.
      def after_build_hook(resource)
        resource.request_id = params[:request_id] if params[:request_id].present?
        # Resolve the default workflow now, not just at save time (the
        # model's own before_validation callback - see
        # Proposal#set_default_workflow) - this form shows workflow_id
        # as a real select, so the right option needs to already be
        # selected when the page first renders, not only once the form
        # posts. Same as OrdersController's own after_build_hook.
        resource.send(:set_default_workflow)
      end

      # Completing the originating Request's "Approved to raise a
      # Proposal" transition is Proposal's own responsibility now (see
      # CompletesParentTransition) - it happens via a real after_create
      # callback on the model, not this hook, so it fires for every
      # path that creates a Proposal, not just this one controller
      # action.
      def after_create_hook(resource)
        # Include any additional requirements for creating related entities here.
      end

      def after_update_hook(resource)
        # Include any additional requirements for updating related entities here.
      end

      # request_id/discipline_id are attr_readonly - excluded once
      # @resource is persisted (update), since Rails raises immediately
      # on any attempt to reassign one, even to its own current value.
      # Both are still permitted on create, before @resource is
      # persisted.
      def resource_params
        permitted = params.require(:change_management_proposal)
          .permit(:description, :cost_benefit_analysis, :risk_assessment, :engineering_design,
            :request_id, :discipline_id, :workflow_id, document_ids: [])
        @resource&.persisted? ? permitted.except(:request_id, :discipline_id) : permitted
      end
  end
end
