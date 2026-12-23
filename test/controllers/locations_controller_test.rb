# frozen_string_literal: true
require "helpers/controller_test_helper"
  class LocationsControllerTest < ActionController::TestCase
    include Devise::Test::ControllerHelpers

    include ControllerTestHelper
    setup do
      @nesting = :project
      setup_projects_and_users

      # Location has a single required role (Location.required_role) -
      # grant it directly, the way ChangeManagement::Request grants
      # :team_member (:project nesting has no single role convention the
      # way discipline-nested resources do).
      @accredited_user = create(:user)
      @accredited_user.grant(resource_class.required_role, @project)
      @accredited_user_other_project = create(:user)
      @accredited_user_other_project.grant(resource_class.required_role, @other_project)

      # Set up in and out of scope instances of location
      @resource = create(:location, project: @project)
      @other_resource = create(:location, project: @other_project)
    end

    # Single-copy tests - see NestedResourcesController#copy_from_source_resource.
    test "accredited user can prefill new form by copying a location in the same project" do
      sign_in_and_set_project @accredited_user, @project
      get :new, params: new_params.merge(copy_from_id: @resource.id)
      assert_response :success
      copied = assigns(:location)
      assert_equal @resource.name, copied.name
      assert_equal @resource.exposure, copied.exposure
    end

    test "accredited user cannot copy from a location in another project" do
      sign_in_and_set_project @accredited_user, @project
      get :new, params: new_params.merge(copy_from_id: @other_resource.id)
      assert_forbidden
    end

    private

      # Set the expected params for a valid resource
      def create_params
        { location: {
          name: "Location Name",
          description: "Test",
          exposure: "other",
          exposure_notes: nil,
          corrosivity: "other",
          corrosivity_notes: nil,
          parent_id: nil
        } }
      end

      # Attribute changes can reuse create_params - no read-only attributes.
      def update_params
        create_params
      end

      # Set invalid resource param for tests.
      def invalid_param
        { location: { name: "a" * 51 } }  # Exceeds maximum length
      end

      # Nominate an attribute to get changed during update tests.
      def update_attribute_name
        :description
      end

      # Nominate a valid value to update the attribute to, observe the correct type.
      def updated_attribute_value
        "New description"
      end
  end
