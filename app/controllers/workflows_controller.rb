# frozen_string_literal: true
class WorkflowsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_workflow, only: [:show, :edit, :update, :destroy, :clone_to_project]
  before_action :set_swatch, only: [:index, :show]

  # GET /workflows
  def index
    authorize Workflow, :index?
    @q = policy_scope(Workflow).ransack(params[:q])
    @pagy, @workflows = pagy(@q.result)
  end

  # GET /workflows/1
  def show
    authorize @workflow
    @neighbours = Navigator.new(scope: @scope, record: @workflow).neighbours
    @can_edit_graph = policy(Workflows::Stage.new).new?
    # Not policy_scope(Project) - clone_to_project? already gates who may
    # do this at all (the same global trust tier as create?), and isn't
    # meant to be limited to projects the current viewer personally holds
    # a role on.
    @projects = Project.ordered if policy(@workflow).clone_to_project?
  end

  # GET /workflows/new
  def new
    @workflow = Workflow.new
    authorize @workflow
    setup_form
  end

  # POST /workflows
  def create
    @workflow = Workflow.new(resource_params)
    authorize @workflow

    if @workflow.save
      flash[:success] = t('flash.create.notice',
        resource_name: t('activerecord.models.workflow.one'))
      redirect_to @workflow
    else
      flash[:alert] = t('flash.create.alert',
        resource_name: t('activerecord.models.workflow.one').downcase)
      setup_form
      render :new, status: :unprocessable_content
    end
  end

  # GET /workflows/1/edit
  def edit
    authorize @workflow
    setup_form
  end

  # PATCH/PUT /workflows/1
  def update
    authorize @workflow
    if @workflow.update(resource_params)
      flash[:success] = t('flash.update.notice',
        resource_name: t('activerecord.models.workflow.one'))
      redirect_to @workflow
    else
      flash[:alert] = t('flash.update.alert',
        resource_name: t('activerecord.models.workflow.one').downcase)
      setup_form
      render :edit, status: :unprocessable_content
    end
  end

  # DELETE /workflows/1
  def destroy
    authorize @workflow
    if @workflow.destroy
      flash[:success] = t('flash.destroy.notice',
        resource_name: t('activerecord.models.workflow.one'))
    else
      flash[:alert] = t('flash.destroy.alert',
        resource_name: t('activerecord.models.workflow.one').downcase)
    end
    redirect_to workflows_path
  end

  # POST /workflows/1/clone_to_project
  def clone_to_project
    authorize @workflow
    # Not policy_scope(Project) - see the matching note on @projects in
    # #show.
    project = Project.find_by(id: params[:project_id])
    raise ApplicationController::ConflictError, :out_of_scope if project.nil?

    clone = @workflow.clone_for(project)
    flash[:success] = t('workflows.clone_to_project.notice', project: project.label)
    redirect_to clone
  end

  private

    def set_workflow
      @scope = policy_scope(Workflow)
      @workflow = @scope.find_by(id: params[:id])
      raise ApplicationController::ConflictError, :out_of_scope if @workflow.nil?
    end

    def set_swatch
      @swatch = Swatch.find_by(name: "app_theme")
    end

    def setup_form
      set_swatch
    end

    def resource_params
      params.require(:workflow)
      .permit(:name, :code)
    end
end
