# frozen_string_literal: true
class ComplianceStrategiesController < ApplicationController
  before_action :authenticate_user!
  before_action :set_compliance_strategy, only: [:show, :edit, :update, :destroy]
  before_action :set_swatch, only: [:index, :show]

  # GET /compliance_strategies
  def index
    authorize ComplianceStrategy, :index?
    @q = policy_scope(ComplianceStrategy).ransack(params[:q])
    @pagy, @compliance_strategies = pagy(@q.result)
  end

  # GET /compliance_strategies/1
  def show
    authorize @compliance_strategy
    @neighbours = Navigator.new(scope: @scope, record: @compliance_strategy).neighbours
  end

  # GET /compliance_strategies/new
  def new
    @compliance_strategy = ComplianceStrategy.new
    authorize @compliance_strategy
    setup_form
  end

  # POST /compliance_strategies
  def create
    @compliance_strategy = ComplianceStrategy.new(resource_params)
    authorize @compliance_strategy

    if @compliance_strategy.save
      flash[:success] = t('flash.create.notice',
        resource_name: t('activerecord.models.compliance_strategy.one'))
      redirect_to @compliance_strategy
    else
      flash[:alert] = t('flash.create.alert',
        resource_name: t('activerecord.models.compliance_strategy.one').downcase)
      setup_form
      render :new, status: :unprocessable_content
    end
  end

  # GET /compliance_strategies/1/edit
  def edit
    authorize @compliance_strategy
    setup_form
  end

  # PATCH/PUT /compliance_strategies/1
  def update
    authorize @compliance_strategy
    if @compliance_strategy.update(resource_params)
      flash[:success] = t('flash.update.notice',
        resource_name: t('activerecord.models.compliance_strategy.one'))
      redirect_to @compliance_strategy
    else
      flash[:alert] = t('flash.update.alert',
        resource_name: t('activerecord.models.compliance_strategy.one').downcase)
      setup_form
      render :edit, status: :unprocessable_content
    end
  end

  # DELETE /compliance_strategies/1
  def destroy
    authorize @compliance_strategy
    if @compliance_strategy.destroy
      flash[:success] = t('flash.destroy.notice',
        resource_name: t('activerecord.models.compliance_strategy.one'))
    else
      flash[:alert] = t('flash.destroy.alert',
        resource_name: t('activerecord.models.compliance_strategy.one').downcase)
    end
    redirect_to compliance_strategies_path
  end

  private

    def set_compliance_strategy
      @scope = policy_scope(ComplianceStrategy)
      @compliance_strategy = @scope.find_by(id: params[:id])
      raise ApplicationController::ConflictError, :out_of_scope if @compliance_strategy.nil?
    end

    def set_swatch
      @swatch = Swatch.find_by(name: "app_theme")
    end

    def setup_form
      set_swatch
    end

    def resource_params
      params.require(:compliance_strategy)
      .permit(:name, :code)
    end
end
