require "application_system_test_case"
require "helpers/nested_resource_system_tests"
  class LocationsSystemTest < ApplicationSystemTestCase
    include Devise::Test::IntegrationHelpers
    include Warden::Test::Helpers
    include ActionView::Helpers::NumberHelper
    include NestedResourceSystemTests

    # The only two routes that actually vary by nesting type - everything
    # else (content check, show, new, edit, update, delete) is handled
    # generically by NestedResourceSystemTests.
    def resource_index_path
      project_locations_path(@project)
    end

    def new_resource_path
      new_project_location_path(@project)
    end

    setup do
      setup_common_data
      # Reuse the project-scoped tiers setup_projects_and_users already
      # created - this resource isn't discipline-scoped, so there's no
      # functional role to grant a separate accredited_user.
      @accredited_user = @project_manager
      @admin = @project_admin
      setup_model_specific_data
    end

    def setup_model_specific_data
      setup_nested_resources(:project, @project)
      @resource_index_header = I18n.t("locations.index.header", scope_text: [t('activerecord.models.project.one'), @project.label].join(': '))
      @resource_index_title = I18n.t("locations.index.title")

      # List fields that should appear in index.
      # The generator will include test for sort link header for each included field,
      # and test for an appropriate value field for the type.
      @index_fields = %i[name description exposure exposure_notes corrosivity corrosivity_notes]

      # List index fields that should have ransack search capability.
      # The generator will only build and test for "contains" predicates (_cont).
      # Don't include numeric or date fields here, add model specific tests for these later in this file if required.
      @search_fields = %i[name description exposure exposure_notes corrosivity corrosivity_notes]

      # List all attribute fields that should appear in show.
      @show_fields = %i[name description exposure exposure_notes corrosivity corrosivity_notes]

      # List all associations that should have a collapsible card on the show view.
      @show_associations = %i[]

      # List all fields that should appear in forms (usually all).
      # New and edit required separately because some models have read only fields that can't be edited.
      # Set a differrent valid value for the field if it is required to be unique, otherwise set nil for factory default.
      @new_fields = { name: nil, description: nil, exposure: nil, exposure_notes: nil, corrosivity: nil, corrosivity_notes: nil }
      @edit_fields = @new_fields
    end

    def fill_in_model_specific_fields
      # Code for filling in any fields that don't follow the assumed pattern of the field type.
      # E.g. numeric fields with a drop down selector.
    end
  end
