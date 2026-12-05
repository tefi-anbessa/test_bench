# frozen_string_literal: true
class IssuesController < ApplicationController
  before_action :authenticate_user!
  before_action :require_project!, only: [ :new, :create, :edit, :update ]
  before_action :set_document, only: [ :index, :new, :create ]
  before_action :set_issue, only: [ :show, :edit, :update, :destroy, :perform_transition ]
  before_action :set_swatch, only: [ :index, :show ]

  # GET /documents/:document_id/issues
  def index
    authorize @document
    @q = @document.issues.ransack(params[:q])
    @pagy, @issues = pagy(@q.result)
    # This index is always scoped to a single document, hence a single
    # discipline/project, and IssuePolicy's show?/edit?/destroy? only depend
    # on those - so every row gets an identical answer. Compute it once -
    # see ApplicationController#permissions_for.
    @permissions = permissions_for(@document.issues.build)
  end

  # GET /issues/1
  def show
    authorize @document
    @neighbours = Navigator.new(scope: @scope, record: @issue).neighbours
    @available_transitions = Array(@issue.current_stage&.transitions).select do |transition|
      policy_for([@issue, transition], Workflows::TransitionPolicy).perform?
    end
  end

  # GET /documents/:document_id/issues/new
  def new
    @issue = @document.issues.build
    authorize @document
    setup_form
  end

  # POST /documents/:document_id/issues
  def create
    @issue = @document.issues.build(create_params)
    authorize @document

    if @issue.save
      flash[:success] = t('flash.create.notice', 
        resource_name: t('activerecord.models.issue.one'))
      set_swatch
      redirect_to @issue
    else
      flash[:alert] = t('flash.create.alert', 
        resource_name: t('activerecord.models.issue.one').downcase)
      setup_form
      render :new, status: :unprocessable_content
    end
  end

  # GET /issues/1/edit
  def edit
    authorize @document
    setup_form
  end

  # PATCH/PUT /issues/1
  def update
    authorize @document
    if @issue.update(resource_params)
      flash[:success] = t('flash.update.notice', 
        resource_name: t('activerecord.models.issue.one'))
      set_swatch
      redirect_to @issue
    else
      flash[:alert] = t('flash.update.alert', 
        resource_name: t('activerecord.models.issue.one').downcase)
      setup_form
      render :edit, status: :unprocessable_content 
    end
  end

  # POST /issues/1/transitions/1
  def perform_transition
    @transition = @issue.current_stage&.transitions&.find_by(id: params[:transition_id])
    raise ApplicationController::ConflictError, :not_found if @transition.nil?
    # Not a plain `authorize [@issue, @transition], ...` call - Pundit's
    # NotAuthorizedError carries whatever record it's given straight into
    # ApplicationController's shared rescue_from handler, which calls
    # record.model_name on it (see app/controllers/application_controller.rb);
    # an array record would raise NoMethodError there instead of a clean
    # 403. policy_for (same "explicit policy class" helper used elsewhere
    # in this controller base) does the check without raising, so the
    # record handed to Pundit on failure can stay the plain @issue.
    unless policy_for([@issue, @transition], Workflows::TransitionPolicy).perform?
      raise Pundit::NotAuthorizedError.new(query: :perform?, record: @issue, policy: Workflows::TransitionPolicy)
    end

    event = @issue.transition_events.build(
      transition: @transition,
      user: current_user,
      comment: params[:comment]
    )
    # event.save and the current_stage update must succeed or fail
    # together - without the transaction, a raised update! after a
    # successful event.save would leave a TransitionEvent on record for a
    # move current_stage never actually reflects.
    if ActiveRecord::Base.transaction { event.save && @issue.update!(current_stage: @transition.to_stage) }
      flash[:success] = t('flash.transition.notice', transition: @transition.name)
    elsif event.errors[:comment].any?
      flash[:alert] = t('flash.transition.alert_missing_comment', transition: @transition.name)
    else
      flash[:alert] = t('flash.transition.alert', transition: @transition.name)
    end
    redirect_to @issue
  end

  # DELETE /issues/1
  def destroy
    authorize @document
    if @issue.destroy
      flash[:success] = t('flash.destroy.notice', 
        resource_name: t('activerecord.models.issue.one'))
    else
      flash[:alert] = t('flash.destroy.alert', 
        resource_name: t('activerecord.models.issue.one').downcase)
    end
    set_swatch
    redirect_to document_issues_path(@document)
  end

  private

    def set_document
      @document = policy_scope(Document).find_by(id: params[:document_id])
      raise ApplicationController::ConflictError, :out_of_scope if @document.nil?
      @discipline = @document.discipline
    end

    def set_issue
      @issue = policy_scope(Issue).find_by(id: params[:id])
      raise ApplicationController::ConflictError, :not_found if @issue.nil?
      @document = @issue.document
      raise ApplicationController::ConflictError, :out_of_scope unless policy_scope(Document).include?(@document)
      @discipline = @document.discipline
      @scope = policy_scope(Issue).joins(document: { discipline: :project } ).where(documents: { id: @document.id })
    end

    def set_swatch
      @swatch = @discipline.swatch ||
                @discipline.backing_module&.swatch ||
                Swatch.find_by(name: "app_theme")
    end

    def setup_form
      @source_formats = policy_scope(SourceFormat).order(:vendor, :title, :revision)
      @compliance_strategy_steps = @document.doc_type.compliance_strategy.steps
      set_swatch
    end

    def create_params
      params.require(:issue)
      .permit(:code, :reason, :source_format_id, :compliance_strategy_step_id)
    end

    # compliance_strategy_step_id is set once at creation and not changed
    # on edit (attr_readonly on Issue - matches Document's
    # create_params/resource_params split).
    def resource_params
      params.require(:issue)
      .permit(:code, :reason, :source_format_id)
    end
end
