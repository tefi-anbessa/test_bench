# frozen_string_literal: true
  class LocationsController < ApplicationController
    include NestedResourcesController
    include Versionable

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
  end
