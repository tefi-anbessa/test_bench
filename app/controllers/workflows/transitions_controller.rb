# frozen_string_literal: true

# Managed inline on its Workflow's own show page - no index/show of its
# own, see WorkflowsController#show. from_stage_id/to_stage_id are plain
# selects scoped to the workflow's own stages - no graph-visualization
# builder.
class Workflows::TransitionsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_workflow, only: [:new, :create]
  before_action :set_transition, only: [:edit, :update, :destroy]

  # GET /workflows/:workflow_id/transitions/new
  def new
    # from_stage has nowhere else to read @workflow from at this point (no
    # form has been submitted yet) - an unsaved, never-persisted Stage
    # exists purely so Workflows::TransitionPolicy#new? can resolve
    # record.from_stage.workflow.project. Workflows::Stage.new(workflow:),
    # never @workflow.stages.build, so this doesn't leak into @workflow's
    # own already-loaded stages collection (see
    # .claude/plans/workflow-engine.md's build-leak note).
    @transition = Workflows::Transition.new(from_stage: Workflows::Stage.new(workflow: @workflow))
    authorize @transition
    setup_form
  end

  # POST /workflows/:workflow_id/transitions
  def create
    @transition = Workflows::Transition.new(resource_params)
    authorize @transition

    if @transition.save
      flash[:success] = t('flash.create.notice',
        resource_name: t('activerecord.models.workflows/transition.one'))
      redirect_to @workflow
    else
      flash[:alert] = t('flash.create.alert',
        resource_name: t('activerecord.models.workflows/transition.one').downcase)
      setup_form
      render :new, status: :unprocessable_content
    end
  end

  # GET /transitions/1/edit
  def edit
    authorize @transition
    setup_form
  end

  # PATCH/PUT /transitions/1
  def update
    authorize @transition
    if @transition.update(resource_params)
      flash[:success] = t('flash.update.notice',
        resource_name: t('activerecord.models.workflows/transition.one'))
      redirect_to @workflow
    else
      flash[:alert] = t('flash.update.alert',
        resource_name: t('activerecord.models.workflows/transition.one').downcase)
      setup_form
      render :edit, status: :unprocessable_content
    end
  end

  # DELETE /transitions/1
  def destroy
    authorize @transition
    workflow = @workflow
    if @transition.destroy
      flash[:success] = t('flash.destroy.notice',
        resource_name: t('activerecord.models.workflows/transition.one'))
    else
      flash[:alert] = t('flash.destroy.alert',
        resource_name: t('activerecord.models.workflows/transition.one').downcase)
    end
    redirect_to workflow
  end

  private

    def set_workflow
      @workflow = policy_scope(Workflow).find_by(id: params[:workflow_id])
      raise ApplicationController::ConflictError, :out_of_scope if @workflow.nil?
    end

    def set_transition
      @transition = policy_scope(Workflows::Transition).find_by(id: params[:id])
      raise ApplicationController::ConflictError, :out_of_scope if @transition.nil?
      @workflow = @transition.from_stage.workflow
    end

    def setup_form
      @swatch = Swatch.find_by(name: "app_theme")
      @stages = @workflow.stages.order(:position)
    end

    def resource_params
      params.require(:workflows_transition)
      .permit(:name, :comment_required, :from_stage_id, :to_stage_id)
    end
end
