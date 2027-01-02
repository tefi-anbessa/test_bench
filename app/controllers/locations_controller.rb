# frozen_string_literal: true
  class LocationsController < ApplicationController
    include NestedResourcesController
    include Versionable
    include Importable
    include ExportableResource

    # import/create_import need the same @project resolution as new/create,
    # and set_swatch for the import view - neither is in
    # NestedResourcesController's own before_action lists. Distinctly-named
    # wrappers, not a second bare `before_action :set_parent`/
    # `:require_project!` - see CableTypesController's own comment on why
    # that would silently replace the concern's own registration instead of
    # adding to it.
    before_action :set_parent_for_import, only: %i[import create_import]
    before_action :require_project_for_import!, only: %i[import create_import]
    before_action :set_swatch, only: %i[import create_import]
    before_action :set_parent_for_export, only: :export

    # GET /resource or /resource.json
    def index
      index_resource
    end

    # GET /resources/1 or /resources/1.json
    def show
      show_resource
    end

    # GET /resources/new
    def new
      new_resource
    end

    # POST /resources or /resources.json
    def create
      create_resource
    end

    # GET /resources/1/edit
    def edit
      edit_resource
    end

    # PATCH/PUT /resources/1 or /resources/1.json
    def update
      update_resource
    end

    # DELETE /resources/1 or /resources/1.json
    def destroy
      destroy_resource
    end

    private

      def set_parent_for_import
        set_parent
      end

      def set_parent_for_export
        set_parent
      end

      def require_project_for_import!
        require_project!
      end

      def versioned_record
        @resource
      end

      def setup_additional_form_data
        # Include setup for form variables such as select fields.
        # Excludes @location itself and any of its descendants - either
        # would create a circular reference (see Hierarchical#prospective_parents).
        @parents = @location.prospective_parents(policy_scope(Location))
      end

      def after_create_hook(resource)
        # Include any additional requirements for creating related entities here.
      end

      def after_update_hook(resource)
        # Include any additional requirements for updating related entities here.
      end

      def resource_params
        params.require(:location)
        .permit(:name, :description, :exposure, :exposure_notes, :corrosivity,
          :corrosivity_notes, :parent_id)
      end

      # === Importable concern hooks (see app/controllers/concerns/importable.rb) ===

      def importer_key
        "locations"
      end

      def authorize_import!
        authorize new_resource_probe, :import?
      end

      # === ExportableResource concern hooks (see app/controllers/concerns/exportable_resource.rb) ===

      def export_model_class
        Location
      end

      def export_records
        scope_to_parent(policy_scope(Location)).ransack(params[:q]).result.includes(:parent)
      end

      def authorize_export!
        authorize new_resource_probe, :export?
      end
  end
