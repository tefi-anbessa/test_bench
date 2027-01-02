# frozen_string_literal: true
class IssuesController < ApplicationController
  include DocumentContentExport

  before_action :authenticate_user!
  before_action :require_project!, only: [ :new, :create, :edit, :update ]
  before_action :set_document, only: [ :index, :new, :create ]
  before_action :set_issue, only: [ :show, :edit, :update, :destroy, :perform_transition, :show_snapshot, :export_snapshot ]
  before_action :set_swatch, only: [ :index, :show, :show_snapshot ]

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
    @issue = @document.issues.build(
      compliance_strategy_step: default_compliance_strategy_step,
      source_format: default_source_format)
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
    authorize @issue
    setup_form
  end

  # PATCH/PUT /issues/1
  def update
    authorize @issue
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
    raise ApplicationController::ConflictError, :out_of_scope if @transition.nil?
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

    # Every transition on a :file-storage_type doc type needs an explicit
    # answer about the file - a genuinely new upload, or a deliberate
    # confirmation that it's unchanged - never a silent default either
    # way (see .claude/plans/export-engine.md). Checked before building
    # anything, unlike the comment_required? case below, since this
    # applies to every transition on such a doc type, not a flag on the
    # transition itself.
    if file_decision_missing?
      flash[:alert] = t('flash.transition.alert_missing_file_decision', transition: @transition.display_name)
      return redirect_to @issue
    end

    event = @issue.transition_events.build(
      transition: @transition,
      user: current_user,
      comment: params[:comment]
    )
    # event.save, the current_stage update, and the data/file snapshot
    # capture must all succeed or fail together - without the
    # transaction, a later step raising would leave an earlier one on
    # record for a move that never actually completed.
    success =
      begin
        ActiveRecord::Base.transaction do
          event.save && @issue.update!(current_stage: @transition.to_stage) &&
            DataSnapshot.capture_for!(event, file: params[:snapshot_file],
              file_unchanged: params[:file_unchanged].present?)
        end
      rescue ActiveRecord::RecordInvalid
        false
      end

    if success
      flash[:success] = t('flash.transition.notice', transition: @transition.display_name)
    elsif event.errors[:comment].any?
      flash[:alert] = t('flash.transition.alert_missing_comment', transition: @transition.display_name)
    else
      flash[:alert] = t('flash.transition.alert', transition: @transition.display_name)
    end
    redirect_to @issue
  end

  # GET /issues/1/transition_events/1/snapshot
  # Read-only view of this one transition event's reconstructed content
  # (see DataSnapshot.content_as_of) - only reachable for a :data_snapshot
  # doc type; a :file doc type's history links straight to its attached
  # file instead (see shared/_transition_history).
  def show_snapshot
    authorize @document, :show?
    @transition_event = @issue.transition_events.find(params[:event_id])
    @snapshot_content = DataSnapshot.content_as_of(@transition_event)
  end

  # GET /issues/1/transition_events/1/export.xlsx - the same content as
  # show_snapshot, as a spreadsheet download. An optional group_by param,
  # one of the content model's export_group_by_keys, gives one sheet per
  # value.
  def export_snapshot
    authorize @document, :export?
    raise ApplicationController::ConflictError, :invalid_type unless @document.doc_type.storage_type_data_snapshot?
    transition_event = @issue.transition_events.find(params[:event_id])
    send_document_export(@document, DataSnapshot.content_as_of(transition_event), transition_event: transition_event)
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

    def file_decision_missing?
      @issue.document.doc_type.storage_type_file? &&
        params[:snapshot_file].blank? && params[:file_unchanged].blank?
    end

    def set_document
      @document = policy_scope(Document).find_by(id: params[:document_id])
      raise ApplicationController::ConflictError, :out_of_scope if @document.nil?
      @discipline = @document.discipline
    end

    def set_issue
      @issue = policy_scope(Issue).find_by(id: params[:id])
      raise ApplicationController::ConflictError, :out_of_scope if @issue.nil?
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
      # Scoped to Orders that already list this document among their
      # affected documents (see Document#orders) - an Issue can only cite
      # a Change Order that actually covers it.
      @orders = @document.orders.order(:created_at)
      @compliance_strategy_steps = @document.doc_type.compliance_strategy.steps
      @can_override_workflow = policy(@issue).override_workflow?
      @workflow_options = @can_override_workflow ? @issue.workflow_override_candidates : []
      set_swatch
    end

    # The milestone select defaults to the next step after whichever one
    # the document's other issues have already gone furthest with - a
    # convenience, not enforced (see docs/ROLES_AND_PERMISSIONS.md and
    # .claude/plans/workflow-engine.md - real projects need the exception
    # of skipping ahead or redoing an earlier milestone sometimes).
    def default_compliance_strategy_step
      strategy = @document.doc_type.compliance_strategy
      steps = strategy.steps
      # Nothing stops an Issue's milestone from belonging to a different
      # ComplianceStrategy than its document's own (see the compliance_strategy_step
      # factory's comment) - only count prior issues actually on this strategy's
      # sequence toward "furthest completed so far".
      used_positions = @document.issues
        .filter_map(&:compliance_strategy_step)
        .select { |step| step.compliance_strategy_id == strategy.id }
        .map(&:position)
      return steps.first if used_positions.empty?
      steps.where("position > ?", used_positions.max).first || steps.first
    end

    # For a data_snapshot DocType, source_format is irrelevant (it
    # describes an uploaded file's authoring application - see
    # SourceFormat - and a data_snapshot Issue has no file). Defaults the
    # new form's select to the "Internal" placeholder row instead of
    # leaving the user to pick a meaningless one.
    def default_source_format
      return nil unless @document.doc_type.storage_type_data_snapshot?
      SourceFormat.find_by(title: "Internal")
    end

    def create_params
      params.require(:issue)
      .permit(:revision_code, :reason, :source_format_id, :compliance_strategy_step_id, :file, :change_order_id)
      .merge(workflow_override_params)
    end

    # compliance_strategy_step_id is set once at creation and not changed
    # on edit (attr_readonly on Issue - matches Document's
    # create_params/resource_params split). workflow_id can still change on
    # edit, until the issue starts progressing (see
    # Issue#workflow_immutable_once_started). change_order_id has no such
    # restriction - which Change Order authorized a revision can be
    # recorded after the fact just as easily as at creation.
    def resource_params
      params.require(:issue)
      .permit(:revision_code, :reason, :source_format_id, :change_order_id)
      .merge(workflow_override_params)
    end

    # Only a data_controller/project_admin (or admin) may set or change the
    # per-issue workflow override - see IssuePolicy#override_workflow?. Not
    # exposed to an ordinary :designer at all, regardless of what the
    # submitted params contain. @issue isn't built yet when this runs as
    # part of #create - Issue.new(document:), never @document.issues.build,
    # so this probe doesn't leak into an already-loaded @document.issues
    # collection (see .claude/plans/workflow-engine.md's #build-leak note).
    def workflow_override_params
      return {} unless params[:issue]&.key?(:workflow_id)
      probe = @issue || Issue.new(document: @document)
      return {} unless policy(probe).override_workflow?
      { workflow_id: params[:issue][:workflow_id].presence }
    end
end
