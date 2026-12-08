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
    # Adding, editing, or deleting a stage/transition all follow the same
    # matrix: global-admin-only while @workflow is global, this project's
    # own data_controller/project_admin once it's been cloned.
    # Workflows::StagePolicy/TransitionPolicy's own new?/edit? implement
    # the identical check scoped off record.workflow - WorkflowPolicy#edit?
    # is used directly here since it's already scoped to this @workflow,
    # with nothing further to gain from checking a per-stage/transition
    # instance as well.
    @can_edit_graph = policy(@workflow).edit?
    # Not policy_scope(Project) - restricted directly below to the
    # projects this specific user may actually clone into (see
    # WorkflowPolicy#clone_to_project_for?), which is narrower than
    # policy_scope(Project)'s "every project I hold any role on".
    if policy(@workflow).clone_to_project?
      @projects = Project.ordered.select { |project| policy_for([@workflow, project], WorkflowPolicy).clone_to_project_for? }
    end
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
    unless policy_for([@workflow, project], WorkflowPolicy).clone_to_project_for?
      raise Pundit::NotAuthorizedError.new(query: :clone_to_project_for?, record: @workflow, policy: WorkflowPolicy)
    end

    clone = @workflow.clone_for(project,
      code: params[:code].presence || @workflow.suggested_variant_code(project),
      variant_reason: params[:variant_reason])

    if clone.persisted?
      flash[:success] = t('workflows.clone_to_project.notice', project: project.label)
      redirect_to clone
    else
      flash[:alert] = t('workflows.clone_to_project.alert')
      @clone_errors = clone.errors
      set_swatch
      @neighbours = Navigator.new(scope: @scope, record: @workflow).neighbours
      @can_edit_graph = policy(@workflow).edit?
      if policy(@workflow).clone_to_project?
        @projects = Project.ordered.select { |p| policy_for([@workflow, p], WorkflowPolicy).clone_to_project_for? }
      end
      render :show, status: :unprocessable_content
    end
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
      .permit(:name, :code, :variant_reason)
    end
end
