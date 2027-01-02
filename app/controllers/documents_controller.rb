# frozen_string_literal: true
class DocumentsController < ApplicationController
  include NestedResourcesController
  include Versionable
  include DocumentContentExport
  include ExportableResource

  before_action :set_parent_for_export, only: :export

  # GET /documents
  def index
    index_resource
    @orphans = Document.where(doc_type_id: nil)
  end

  # GET /documents/1
  def show
    show_resource
  end

  # GET /documents/new
  # Document has no direct discipline association (it's indirect, via
  # doc_type - see Document#discipline) - @discipline.documents.build isn't
  # usable (has_many :through can't build new records that way), so this
  # can't go through the generic new_resource/create_resource, unlike every
  # other NestedResourcesController consumer so far.
  def new
    # @resource kept in sync with @document - the generic setup_form calls
    # instance_variable_set(resource_var_name, @resource), which would
    # otherwise stomp @document back to nil (@resource is never set by
    # anything else on this path, since new_resource isn't used here).
    @document = @resource = Document.new(creation_discipline: @discipline)
    # Built unconditionally so the form's content_model select always has
    # something to render fields_for against - which doc_type's storage
    # type applies isn't known until the form is submitted (see
    # documents/_form.html.erb).
    @document.build_data_snapshot_source
    authorize @document, :new?
    setup_form
  end

  # POST /documents
  def create
    @document = @resource = Document.new(create_params.merge(creation_discipline: @discipline))
    authorize @document, :create?

    if @document.save
      flash[:success] = t('flash.create.notice',
        resource_name: t('activerecord.models.document.one'))
      redirect_to @document
    else
      # Same reasoning as #new's own build_data_snapshot_source - a blank
      # content_model submission gets discarded entirely by reject_if:
      # :all_blank, so without this the content_model select would have
      # nothing to render fields_for against on redisplay.
      @document.build_data_snapshot_source if @document.data_snapshot_source.nil?
      flash[:alert] = t('flash.create.alert',
        resource_name: t('activerecord.models.document.one').downcase)
      setup_form
      render :new, status: :unprocessable_content
    end
  end

  # GET /documents/1/edit
  def edit
    edit_resource
  end

  # PATCH/PUT /documents/1
  def update
    update_resource
  end

  # DELETE /documents/1
  def destroy
    destroy_resource
  end

  # GET /documents/1/export_content.xlsx - a :data_snapshot document's
  # current content (DataSnapshot.export_content). An optional group_by
  # param, one of the content model's export_group_by_keys, gives one sheet
  # per value. The index's own export (ExportableResource#export) lists the
  # documents themselves.
  def export_content
    set_resource
    authorize @resource, :export?
    raise ApplicationController::ConflictError, :invalid_type unless @resource.doc_type.storage_type_data_snapshot?
    send_document_export(@resource, DataSnapshot.export_content(@resource))
  end

  private

    def versioned_record
      @resource
    end

    def index_includes(scope)
      scope.includes(doc_type: { discipline: :project })
    end

    def set_parent_for_export
      set_parent
    end

    # @discipline.documents.build (the default - see
    # NestedResourcesController#new_resource_probe) doesn't set up doc_type,
    # so the built record's own #discipline would be nil - creation_discipline
    # is how a new Document actually learns its discipline before doc_type
    # is chosen (see Document#creation_discipline).
    def new_resource_probe
      Document.new(creation_discipline: @discipline)
    end

    def setup_additional_form_data
      # Scoped to the current discipline - unscoped, this let a document get
      # created under @discipline's route while actually filing it under a
      # different doc_type's discipline (see Document#doc_type_matches_discipline).
      @doc_types = policy_scope(DocType).where(discipline: @discipline)
    end

    def create_params
      params.require(:document).permit(:doc_type_id, :title, :notes,
        data_snapshot_source_attributes: [:content_model])
    end

    # Used by the generic update_resource. doc_type_id can change only while
    # the document has no issues (see Document#doc_type_change_allowed);
    # content_model is set once at creation.
    def resource_params
      params.require(:document).permit(:doc_type_id, :title, :notes)
    end

    # === ExportableResource concern hooks (see app/controllers/concerns/exportable_resource.rb) ===

    def export_model_class
      Document
    end

    def export_records
      scope_to_parent(policy_scope(Document)).ransack(params[:q]).result
        .includes(:issues, doc_type: { discipline: :project })
    end

    def authorize_export!
      authorize Document, :export?
    end
end
