# frozen_string_literal: true
class DocTypesController < ApplicationController
  include NestedResourcesController
  include Versionable
  include Importable
  include CopyableResource
  include ExportableResource

  # import/create_import/copy/create_copies need the same @discipline/
  # @project resolution as index/new/create, and set_swatch for their own
  # views - distinctly-named wrappers, not a second before_action under
  # the bare set_parent/require_project! symbols, which would silently
  # replace (not merge with) NestedResourcesController's own registration
  # for index/new/create/edit/update - see CableTypesController's own
  # comment on this (confirmed empirically via the actual callback chain)
  # and TagsController's pre-existing set_parent_for_import/
  # require_project_for_import! wrappers, the same fix already proven out
  # there.
  before_action :set_parent_for_import_and_copy, only: %i[import create_import copy create_copies]
  before_action :require_project_for_import_and_copy!, only: %i[import create_import copy create_copies]
  before_action :set_swatch, only: %i[import create_import copy create_copies]
  before_action :set_parent_for_export, only: :export

  # GET /discipline/:discipline_id/doc_types or GET /project/:project_id/doc_types
  # Can't use the generic index_resource - DocTypePolicy#index? needs the
  # actual Discipline/Project being indexed, not the bare class, so the
  # project-wide and discipline-scoped cases can be gated separately (see
  # DocTypePolicy#index?). Everything past that point is identical to
  # index_resource.
  def index
    authorize(@parent || DocType, :index?, policy_class: DocTypePolicy)
    @q = scope_to_parent(policy_scope(DocType)).ransack(params[:q])
    result = index_includes(@q.result)
    @pagy, @doc_types = pagy(result)
    @orphans = DocType.where(discipline_id: nil)
    @document_counts = counts_by(Document, :doc_type_id, @doc_types.map(&:id))
    if homogeneous_permissions?
      @permissions = permissions_for(new_resource_probe)
    else
      probes = @doc_types.group_by { |r| r.discipline&.id }.except(nil).transform_values(&:first)
      @permissions = permissions_by_group(probes)
    end
    set_swatch
  end

  # GET /doc_types/1
  def show
    show_resource
  end

  # GET /disciplines/:discipline_id/doc_types/new
  def new
    new_resource
  end

  # POST /disciplines/:discipline_id/doc_types
  def create
    create_resource
  end

  # GET /doc_types/1/edit
  def edit
    edit_resource
  end

  # PATCH/PUT /doc_types/1
  def update
    update_resource
  end

  # DELETE /doc_types/1
  def destroy
    destroy_resource
  end

  # GET /disciplines/1/doc_types/copy
  def copy
    copy_resource
  end

  # POST /disciplines/1/doc_types/copy
  def create_copies
    create_copies_resource
  end

  private

    def set_parent_for_import_and_copy
      set_parent
    end

    def set_parent_for_export
      set_parent
    end

    def require_project_for_import_and_copy!
      require_project!
    end

    def versioned_record
      @resource
    end

    def index_includes(scope)
      scope.includes(:compliance_strategy, discipline: :project)
    end

    # code is read-only once created (see DocType), so it's permitted on create only.
    def resource_params
      permitted = [:name, :description, :compliance_strategy_id, :storage_type]
      permitted.unshift(:code) if action_name == "create"
      params.require(:doc_type).permit(*permitted)
    end

    def setup_additional_form_data
      @compliance_strategies = policy_scope(ComplianceStrategy).order(:code)
    end

    # === Importable concern hooks (see app/controllers/concerns/importable.rb) ===

    def importer_key
      "doc_types"
    end

    # Import is only ever reachable discipline-nested (see
    # .claude/plans/backload-copy-import.md's Part 2 correction) - @discipline
    # is always present here, unlike the scaffold generator's own shared
    # template (which also covers a :project-nesting case this model
    # doesn't have, hence its `if @discipline.present?` guard).
    def authorize_import!
      authorize new_resource_probe, :import?
    end

    # === ExportableResource concern hooks (see app/controllers/concerns/exportable_resource.rb) ===

    def export_model_class
      DocType
    end

    def export_records
      scope_to_parent(policy_scope(DocType)).ransack(params[:q]).result
        .includes(:compliance_strategy, discipline: :project)
    end

    # The same gate as #index - see its own comment.
    def authorize_export!
      authorize(@parent || DocType, :export?, policy_class: DocTypePolicy)
    end
end
