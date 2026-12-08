# frozen_string_literal: true

# Managed inline on its ComplianceStrategy's own show page - no index/show
# of its own, see ComplianceStrategiesController#show.
class ComplianceStrategies::StepsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_compliance_strategy, only: [:new, :create]
  before_action :set_step, only: [:edit, :update, :destroy]

  # GET /compliance_strategies/:compliance_strategy_id/steps/new
  def new
    @step = @compliance_strategy.steps.build
    authorize @step
    setup_form
  end

  # POST /compliance_strategies/:compliance_strategy_id/steps
  def create
    @step = @compliance_strategy.steps.build(resource_params)
    authorize @step

    if @step.save
      flash[:success] = t('flash.create.notice',
        resource_name: t('activerecord.models.compliance_strategies/step.one'))
      redirect_to @compliance_strategy
    else
      flash[:alert] = t('flash.create.alert',
        resource_name: t('activerecord.models.compliance_strategies/step.one').downcase)
      setup_form
      render :new, status: :unprocessable_content
    end
  end

  # GET /steps/1/edit
  def edit
    authorize @step
    setup_form
  end

  # PATCH/PUT /steps/1
  def update
    authorize @step
    if @step.update(resource_params)
      flash[:success] = t('flash.update.notice',
        resource_name: t('activerecord.models.compliance_strategies/step.one'))
      redirect_to @step.compliance_strategy
    else
      flash[:alert] = t('flash.update.alert',
        resource_name: t('activerecord.models.compliance_strategies/step.one').downcase)
      setup_form
      render :edit, status: :unprocessable_content
    end
  end

  # DELETE /steps/1
  def destroy
    authorize @step
    compliance_strategy = @step.compliance_strategy
    if @step.destroy
      flash[:success] = t('flash.destroy.notice',
        resource_name: t('activerecord.models.compliance_strategies/step.one'))
    else
      flash[:alert] = t('flash.destroy.alert',
        resource_name: t('activerecord.models.compliance_strategies/step.one').downcase)
    end
    redirect_to compliance_strategy
  end

  private

    def set_compliance_strategy
      @compliance_strategy = policy_scope(ComplianceStrategy).find_by(id: params[:compliance_strategy_id])
      raise ApplicationController::ConflictError, :out_of_scope if @compliance_strategy.nil?
    end

    def set_step
      @step = policy_scope(ComplianceStrategies::Step).find_by(id: params[:id])
      raise ApplicationController::ConflictError, :out_of_scope if @step.nil?
      @compliance_strategy = @step.compliance_strategy
    end

    def setup_form
      @swatch = Swatch.find_by(name: "app_theme")
      @workflows = Workflow.where(project: nil).order(:name)
    end

    def resource_params
      params.require(:compliance_strategies_step)
      .permit(:name, :position, :workflow_id)
    end
end
