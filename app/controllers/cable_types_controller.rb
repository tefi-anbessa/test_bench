class CableTypesController < ApplicationController
  include NestedResourcesController
  include Versionable
  include Importable
  include CopyableResource
  include ExportableResource

  # import/create_import/copy/create_copies need the same @discipline/
  # @project resolution as index/new/create, and set_swatch for their own
  # views - neither is in NestedResourcesController's own before_action
  # lists, since it has no notion of these actions. Registering set_parent/
  # require_project! again under a second before_action with a different
  # `only:` doesn't add a second, independent entry - it replaces the
  # concern's own one, silently breaking it for index/new/create/edit/
  # update (same pitfall TagsController's own set_parent_for_import/
  # require_project_for_import! wrappers already exist to avoid).
  # Distinctly-named wrappers avoid that.
  before_action :set_parent_for_import_and_copy, only: %i[import create_import copy create_copies]
  before_action :require_project_for_import_and_copy!, only: %i[import create_import copy create_copies]
  before_action :set_swatch, only: %i[import create_import copy create_copies]
  before_action :set_parent_for_export, only: :export

  # GET /cable_types or /cable_types.json
  # Can't use the generic index_resource - CableTypePolicy#index? needs the
  # actual Discipline/Project being indexed, not the bare class, so the
  # project-wide and discipline-scoped cases can be gated separately (see
  # CableTypePolicy#index?). Everything past that point is identical to
  # index_resource.
  def index
    authorize(@parent || CableType, :index?, policy_class: CableTypePolicy)
    @q = scope_to_parent(policy_scope(CableType)).ransack(params[:q])
    result = index_includes(@q.result)
    @pagy, @cable_types = pagy(result)
    if homogeneous_permissions?
      @permissions = permissions_for(new_resource_probe)
    else
      probes = @cable_types.group_by { |r| r.discipline&.id }.except(nil).transform_values(&:first)
      @permissions = permissions_by_group(probes)
    end
    set_swatch
  end

  # GET /cable_types/1 or /cable_types/1.json
  def show
    show_resource
  end

  # GET /cable_types/new
  def new
    new_resource
  end

  # POST /cable_types or /cable_types.json
  def create
    create_resource
  end

  # GET /cable_types/1/edit
  def edit
    edit_resource
  end

  # PATCH/PUT /cable_types/1 or /cable_types/1.json
  def update
    update_resource
  end

  # DELETE /cable_types/1 or /cable_types/1.json
  def destroy
    destroy_resource
  end

  # GET /disciplines/1/cable_types/copy
  def copy
    copy_resource
  end

  # POST /disciplines/1/cable_types/copy
  def create_copies
    create_copies_resource
  end

  private

    def set_parent_for_import_and_copy
      set_parent
    end

    def require_project_for_import_and_copy!
      require_project!
    end

    def set_parent_for_export
      set_parent
    end

    def versioned_record
      @resource
    end

    def index_includes(scope)
      # :detail (delegated_type, so polymorphic) needs its own .preload -
      # scope_to_parent's explicit .joins for :discipline/:project nesting
      # would otherwise force Rails to eager_load every included
      # association (including :detail) via LEFT OUTER JOIN, which raises
      # for a polymorphic association.
      scope.includes(:cables, discipline: :project).preload(:detail)
    end

    # A cable type's detail subtype is fixed by its discipline, not chosen
    # on the form - build the right concrete type up front so the nested
    # detail_attributes in resource_params have something to apply to.
    # super must run FIRST, not after - copy_from_source_resource's
    # Copyable.attributes_for_copy copies every one of CableType's own
    # columns verbatim, including the delegated_type's own detail_id/
    # detail_type backing columns, which would otherwise silently repoint
    # this resource's detail at the SOURCE's own persisted detail row
    # (same id) rather than leaving a fresh, destination-typed one -
    # detail must be (re)built after that, not before.
    def after_build_hook(resource)
      detail_class = @discipline.cable_type_detail_class
      raise ApplicationController::ConflictError, :out_of_scope if detail_class.nil?
      source = super
      resource.detail = detail_class.new
      copy_detail_attributes(resource, source, detail_class) if source
    end

    # super (copy_from_source_resource) only copies CableType's own
    # columns - detail is a separate, polymorphic record with no FK of its
    # own to exclude. Only copied when the source's own detail is the same
    # concrete subtype as the destination discipline's - a power cable
    # type's neutral_csa/earth_csa has no equivalent on an instrument
    # cable type's detail, so left blank rather than guessed at, same
    # "don't guess" principle Copyable.find_catalog_match already uses.
    def copy_detail_attributes(resource, source, detail_class)
      return if source.detail.nil? || source.detail.class != detail_class
      resource.detail.assign_attributes(Copyable.attributes_for_copy(source.detail))
    end

    # Bulk-copy (CopyableResource#copy_selected_resources) builds
    # new_resource directly from Copyable.attributes_for_copy, bypassing
    # after_build_hook entirely - the same detail_id/detail_type leak
    # fixed there needs its own fix here, for the same reason.
    def after_bulk_copy_build_hook(new_resource, source)
      detail_class = @parent.cable_type_detail_class
      return if detail_class.nil?
      new_resource.detail = detail_class.new
      copy_detail_attributes(new_resource, source, detail_class)
    end

    def setup_additional_form_data
      @csa_select = Constants.cable.conductor_csa
    end

    # === Importable concern hooks (see app/controllers/concerns/importable.rb) ===

    def importer_key
      "cable_types"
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
      CableType
    end

    def export_records
      scope_to_parent(policy_scope(CableType)).ransack(params[:q]).result
    end

    # The same gate as #index - see its own comment.
    def authorize_export!
      authorize(@parent || CableType, :export?, policy_class: CableTypePolicy)
    end

    # Only allow a list of trusted parameters through. detail_attributes
    # is the union of every discipline's own detail fields - only the
    # ones belonging to this cable type's actual detail_type are ever
    # meaningfully submitted, since the form only renders those.
    def resource_params
      params.require(:cable_type).permit(
        :primary_role, :conductor_material, :groups, :construction, :csa,
        :insulation, :bedding, :armour, :sheath, :bedding_od, :overall_od,
        :temperature_rating, :voltage_rating, :fire_protection,
        :environment_protection, :applicable_standard, :notes,
        detail_attributes: [:neutral_csa, :earth_csa, :individual_screen, :overall_screen, :twist_pitch]
      )
    end
end
