# frozen_string_literal: true

class SwatchesController < ApplicationController
  include Versionable
  before_action :authenticate_user!
  before_action :set_swatch, only: [:show, :edit, :update, :destroy, :show_version, :restore_version]

  # GET /swatches
  def index
    authorize Swatch
    @q = policy_scope(Swatch).ransack(params[:q])
    @pagy, @swatches = pagy(@q.result)
    # SwatchPolicy's show?/edit?/destroy? don't depend on the record at all
    # (just global admin/app_owner checks), so every row gets an identical
    # answer - compute it once. See ApplicationController#permissions_for.
    @permissions = permissions_for(Swatch.new)
  end

  # GET /swatches/1
  def show
    authorize @swatch
    @neighbours = Navigator.new(scope: @scope, record: @swatch).neighbours
    @versions = @swatch.version_history
  end

  # GET /swatches/new
  def new
    @swatch = Swatch.new
    authorize @swatch
    setup_form
  end

  # POST /swatches
  def create
    @swatch = Swatch.new(swatch_params)
    authorize @swatch

    if @swatch.save
      flash[:success] = t('flash.create.notice', resource_name: t('activerecord.models.swatch.one'))
      redirect_to @swatch
    else
      flash[:alert] = t('flash.create.alert', resource_name: t('activerecord.models.swatch.one').downcase)
      render :new, status: :unprocessable_content
    end
  end

  # GET /swatches/1/edit
  def edit
    authorize @swatch
    setup_form
  end

  # PATCH/PUT /swatches/1
  def update
    authorize @swatch
    if @swatch.update(swatch_params)
      flash[:success] = t('flash.update.notice', resource_name: t('activerecord.models.swatch.one'))
      redirect_to @swatch
    else
      flash[:alert] = t('flash.update.alert', resource_name: t('activerecord.models.swatch.one').downcase)
      render :edit, status: :unprocessable_content 
    end
  end

  # DELETE /swatches/1
  def destroy
    authorize @swatch
    if @swatch.destroy
      flash[:success] = t('flash.destroy.notice', resource_name: t('activerecord.models.swatch.one'))
    else
      flash[:alert] = t('flash.destroy.alert', resource_name: t('activerecord.models.swatch.one').downcase)
    end
    redirect_to swatches_path
  end

  private

    def versioned_record
      @swatch
    end

    def resource_var_name
      "@swatch"
    end

    # @swatch is both the resource and its own render theme - already set
    # by Versionable#show_version's instance_variable_set, nothing further
    # to do here (unlike every other controller, #set_swatch here means
    # "load the live @swatch record", not "set theme variables").
    def set_theme_for_history
    end

    def set_swatch
      @swatch = Swatch.find_by(id: params[:id])
      raise ApplicationController::ConflictError, :out_of_scope if @swatch.nil?
      @scope = policy_scope(Swatch)
    end

    def setup_form
      # Add selector setup here.
    end

    def swatch_params
      params.require(:swatch)
      .permit(:name, :bg, :text, :form_bg, :form_field, :card_bg, :card_header_bg, :card_border, 
      :badge_bg, :badge_text, :link_text, :link_hover)
    end
end
