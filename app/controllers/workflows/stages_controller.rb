# frozen_string_literal: true

# Managed inline on its Workflow's own show page - no index/show of its
# own, see WorkflowsController#show.
class Workflows::StagesController < ApplicationController
  before_action :authenticate_user!
  before_action :set_workflow, only: [:new, :create]
  before_action :set_stage, only: [:edit, :update, :destroy]

  # GET /workflows/:workflow_id/stages/new
  def new
    @stage = @workflow.stages.build
    authorize @stage
    setup_form
  end

  # POST /workflows/:workflow_id/stages
  def create
    @stage = @workflow.stages.build(resource_params)
    authorize @stage

    if @stage.save
      flash[:success] = t('flash.create.notice',
        resource_name: t('activerecord.models.workflows/stage.one'))
      redirect_to @workflow
    else
      flash[:alert] = t('flash.create.alert',
        resource_name: t('activerecord.models.workflows/stage.one').downcase)
      setup_form
      render :new, status: :unprocessable_content
    end
  end

  # GET /stages/1/edit
  def edit
    authorize @stage
    setup_form
  end

  # PATCH/PUT /stages/1
  def update
    authorize @stage
    if @stage.update(resource_params)
      flash[:success] = t('flash.update.notice',
        resource_name: t('activerecord.models.workflows/stage.one'))
      redirect_to @stage.workflow
    else
      flash[:alert] = t('flash.update.alert',
        resource_name: t('activerecord.models.workflows/stage.one').downcase)
      setup_form
      render :edit, status: :unprocessable_content
    end
  end

  # DELETE /stages/1
  def destroy
    authorize @stage
    workflow = @stage.workflow
    if @stage.destroy
      flash[:success] = t('flash.destroy.notice',
        resource_name: t('activerecord.models.workflows/stage.one'))
    else
      flash[:alert] = t('flash.destroy.alert',
        resource_name: t('activerecord.models.workflows/stage.one').downcase)
    end
    redirect_to workflow
  end

  private

    def set_workflow
      @workflow = policy_scope(Workflow).find_by(id: params[:workflow_id])
      raise ApplicationController::ConflictError, :out_of_scope if @workflow.nil?
    end

    def set_stage
      @stage = policy_scope(Workflows::Stage).find_by(id: params[:id])
      raise ApplicationController::ConflictError, :out_of_scope if @stage.nil?
      @workflow = @stage.workflow
    end

    def setup_form
      @swatch = Swatch.find_by(name: "app_theme")
      # Standard discipline codes, not real Discipline rows - a Workflow
      # isn't necessarily project-scoped, so offering one specific
      # project's Discipline instance wouldn't make sense here. Same
      # [translated label, code] shape disciplines/_form.html.erb's own
      # copy_from_standard select already uses.
      @discipline_options = Discipline.standard_options.map { |code, attrs|
        [I18n.t("discipline.name.#{code}", default: attrs[:name]), code.to_s]
      }
      # Union of both scopes' valid roles - the required_role_scope select
      # (below) disambiguates which one actually applies; required_role's
      # own inclusion validation catches a mismatched pairing server-side.
      @required_roles = (Role.valid_roles_for(Discipline) + Role.valid_roles_for(Project)).uniq
      @required_role_scopes = Workflows::Stage.required_role_scopes.keys
    end

    def resource_params
      params.require(:workflows_stage)
      .permit(:name, :position, :initial, :required_role, :required_role_scope, :discipline_code)
    end
end
