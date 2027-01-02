module Electrical
  class DemandsController < ApplicationController
    include Versionable
    include ExportableResource
    before_action :authenticate_user!
    before_action :set_tag, only: %i[new create]
    before_action :set_discipline, only: %i[index export]
    before_action :set_demand, only: %i[ show edit update destroy show_version restore_version ]
    before_action :set_swatch, only: %i[index show new edit]

    # GET /demands
    def index
      authorize Electrical::Demand
      @q = policy_scope(Electrical::Demand).ransack(params[:q])
      # Preload what each row links to directly - demandable, incomer and
      # circuit - so none of them issue a query per row (see
      # electrical/demands/_row.html.erb). Demand#tag deliberately always
      # queries fresh (see its comment), so it isn't preloaded here.
      @pagy, @demands = pagy(index_demands)
      @demands, @orphans = @demands.partition(&:demandable)
    end

    # GET /demands/1 or /demands/1.json
    def show
      authorize @demand
      @neighbours = Navigator.new(scope: @scope, record: @demand).neighbours
      @versions = @demand.version_history
      set_downstream_totals
    end

    # GET /tag/1/demands/new
    def new
      @demand = @tag.tagable.build_electrical_demand(frequency: @tag.project&.frequency)
      authorize @demand
    end

    def create
      @demand = @tag.tagable.build_electrical_demand(resource_params.except(:other_supply))
      authorize @demand
      if @demand.save
        flash[:success] = I18n.t('flash.create.notice', 
          resource_name: I18n.t('activerecord.models.electrical/demand.one'))
        redirect_to @demand
        return
      else
        set_swatch
        flash.now[:alert] = I18n.t('flash.create.alert', 
          resource_name: I18n.t('activerecord.models.electrical/demand.one'))
        render 'new', status: :unprocessable_entity
      end
    end

    # GET /demands/1/edit
    def edit
      authorize @demand
      @tag = @demand.tag
    end

    # PATCH/PUT /demands/1 or /demands/1.json
    def update
      authorize @demand
      if @demand.update(resource_params)
        flash[:success] = I18n.t('flash.update.notice', resource_name: I18n.t('activerecord.models.electrical/demand.one'))
        redirect_to @demand
      else
        set_swatch
        flash.now[:alert] = I18n.t('flash.update.alert', resource_name: I18n.t('activerecord.models.electrical/demand.one'))
        render :edit, status: :unprocessable_entity
      end
    end

    # DELETE /demands/1 or /demands/1.json
    def destroy
      authorize @demand
      if @demand.destroy
        flash[:success] = I18n.t('flash.destroy.notice', resource_name: I18n.t('activerecord.models.electrical/demand.one'))
      else
        flash.now[:alert] = I18n.t('flash.destroy.alert', resource_name: I18n.t('activerecord.models.electrical/demand.one'))
      end
      redirect_to discipline_electrical_demands_url(@discipline), status: :see_other
    end

    private

      # The index's demands with its current search applied - what the
      # index pages through and what an export contains.
      def index_demands
        policy_scope(Electrical::Demand).ransack(params[:q]).result.includes(:demandable, :incomer, :circuit)
      end

      # === ExportableResource concern hooks (see app/controllers/concerns/exportable_resource.rb) ===

      def export_model_class
        Electrical::Demand
      end

      # Orphans (no demandable) are left out, as the index lists them
      # separately.
      def export_records
        index_demands.select(&:demandable)
      end

      def authorize_export!
        authorize Electrical::Demand, :export?
      end

      def set_discipline
        @discipline = policy_scope(Discipline).find_by(id: params[:discipline_id])
        raise ApplicationController::ConflictError, :out_of_scope if @discipline.nil?
      end

      def versioned_record
        @demand
      end

      def resource_var_name
        "@demand"
      end

      def set_demand
        @demand = policy_scope(Electrical::Demand).find_by(id: params[:id])
        raise ApplicationController::ConflictError,
          :out_of_scope if @demand.nil?
        if @demand.demandable.present? && @demand.demandable.tag.present?
          @tag = @demand.tag
        else
          raise ApplicationController::ConflictError,
            :record_is_orphan
        end
        @discipline = @demand.demandable.tag.discipline
        @scope = policy_scope(Electrical::Demand)
      end

      def set_tag
        @tag = policy_scope(Tag).find_by(id: params[:tag_id])
        raise ApplicationController::ConflictError, 
          :tag_not_found if @tag.nil?
        raise ApplicationController::ConflictError, 
          :tagable_not_set if @tag.tagable.nil?
        raise ApplicationController::ConflictError, 
          :tag_not_demandable unless Electrical::Demand.demandable_types.include?(@tag.tagable.class.name)
        raise ApplicationController::ConflictError, 
          :tag_already_assigned if @tag.tagable.electrical_demand.present?
        @discipline = @tag.discipline
      end

      def set_swatch
        @swatch = @discipline&.swatch || Electrical::Demand.swatch || Swatch.find_by(name: 'app_theme')
      end

      # For a "summation" basis demand on a distributable (e.g. a switchboard),
      # compute the downstream network's per-phase resultant current. This is
      # a standalone analysis, not persisted onto the demand - see
      # Electrical::DownstreamLoadAnalysis.
      #
      # A problem found in the wiring data (a circular reference, or a
      # single-phase board feeding a three-phase one) is bad data, not a
      # security conflict - show it as a flash/notice on this page rather
      # than raising ConflictError.
      def set_downstream_totals
        return unless @demand.basis == "summation" && @demand.demandable.is_a?(Electrical::Distributable)

        @downstream_totals = Electrical::DownstreamLoadAnalysis.new(@demand.demandable).call
      rescue Electrical::DownstreamLoadAnalysis::AnalysisError => e
        @downstream_analysis_error = e.message
        flash.now[:alert] = e.message
      end

      # Only allow a list of trusted parameters through.
      def resource_params
        params.require(:electrical_demand).permit(:basis, :basis_notes, :config, :supply, :power, :vector, :current, :power_factor,
        :duty, :other_supply, :notes, :frequency)
      end
  end
end