# frozen_string_literal: true
require "test_helper"
require "helpers/controller_test_helper"

class DocTypesControllerTest < ActionController::TestCase
  include Devise::Test::ControllerHelpers
  include ControllerTestHelper

  setup do
    @nesting = :discipline
    # Cannot use standard setup because DocType class module has no matching discipline
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
    setup_accredited_users(:data_controller)
    # Give accredited user the required role just to pass the setup test.
    @accredited_user.grant(:designer, @discipline)
    setup_discipline_resources
    setup_model_specific_data
  end

  def setup_model_specific_data
    # Working ok with standard discipline resource setup.
  end

  # Doc types index permissions are anomalous: only accredited users can access.
  undef test_team_member_can_access_index
  # Index Tests - Success cases
  def test_team_member_can_access_index
    sign_in_and_set_project @accredited_user, @project
    get :index, params: index_params
    assert_response :success
  end

  # Single-copy tests - see NestedResourcesController#copy_from_source_resource.
  # Replaces the old bespoke copy_from template-select field (removed from
  # _form.html.erb/resource_params) with the generic mechanism every other
  # nested resource's own "Copy" button now uses.
  def test_accredited_user_can_prefill_new_form_by_copying_a_doc_type_in_the_same_discipline
    sign_in_and_set_project @accredited_user, @project
    get :new, params: new_params.merge(copy_from_id: @resource.id)
    assert_response :success
    copied = assigns(:doc_type)
    assert_equal @resource.name, copied.name
    assert_equal @resource.compliance_strategy_id, copied.compliance_strategy_id
  end

  def test_accredited_user_cannot_copy_from_a_doc_type_in_another_project
    sign_in_and_set_project @accredited_user, @project
    get :new, params: new_params.merge(copy_from_id: @other_resource.id)
    assert_forbidden
  end

  def test_update_ignores_a_code_change
    sign_in_and_set_project @accredited_user, @project
    original_code = @resource.code
    patch :update, params: { id: @resource.id, doc_type: { code: "NEW", name: "Renamed" } }
    assert_redirected_to @resource
    assert_equal original_code, @resource.reload.code
    assert_equal "Renamed", @resource.name
  end

  private

    # Set the expected params for a valid create
    def create_params
      { doc_type:
        {
        code: 'SCH',
        name: 'Schematic',
        description: "Electrical schematic diagram",
        compliance_strategy_id: create(:compliance_strategy).id,
        storage_type: "file"
        }
    }
    end

    # Set the expected params for a valid update
    def update_params
      create_params
    end

    # Set invalid resource params for tests
    def invalid_param
      { doc_type: { name: "a" * 51 } }  # Exceeds maximum length
    end

    # Nominate an attribute to get changed during update tests
    def update_attribute_name
      :name
    end

    # Nominate a valid value to update the attribute to
    def updated_attribute_value
      "Updated name"
    end
end
