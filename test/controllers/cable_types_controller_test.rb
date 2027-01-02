#frozen_string_literal: true

require "test_helper"
require "helpers/controller_test_helper"
class CableTypesControllerTest < ActionController::TestCase
  include Devise::Test::ControllerHelpers
  include ControllerTestHelper

  setup do
    # Cannot use standard setup because CableType is a catalog model, with
    # its own fixed required_role (:custodian) rather than the discipline's.
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
    setup_accredited_users(:designer)
    setup_discipline_resources
    setup_model_specific_data
    # CableType is nested under discipline - a nesting type ControllerTestHelper
    # already knows about (see #index_params/#new_params/#resource_index_path).
    @nesting = :discipline
  end

  def setup_model_specific_data
    @accredited_user.grant(:custodian, @discipline)
    @accredited_user_other_project.grant(:custodian, @other_discipline)
  end

  test "model specific setup is valid" do
    assert @accredited_user.has_role?(:custodian, @discipline)
    assert @accredited_user_other_project.has_role?(:custodian, @other_discipline)
  end

  # Cable types index permissions are anomalous: only custodians/admins can
  # access (see CableTypePolicy#index?), same reasoning as DocType.
  undef test_team_member_can_access_index
  test "team member can access index" do
    sign_in_and_set_project @accredited_user, @project
    get :index, params: index_params
    assert_response :success
  end

  test "a discipline's index shows its cable type detail columns" do
    sign_in_and_set_project @accredited_user, @project
    get :index, params: index_params
    assert_response :success
    assert_select "th", text: Electrical::CableTypeDetail.human_attribute_name(:neutral_csa)
    assert_select "th", text: Electrical::CableTypeDetail.human_attribute_name(:earth_csa)
    assert_select "th", text: Instrument::CableTypeDetail.human_attribute_name(:twist_pitch), count: 0
  end

  # Single-copy tests - see NestedResourcesController#copy_from_source_resource
  # and CableTypesController#after_build_hook's own detail-copying override.
  test "accredited user can prefill new form by copying a cable type in the same discipline" do
    sign_in_and_set_project @accredited_user, @project
    get :new, params: new_params.merge(copy_from_id: @resource.id)
    assert_response :success
    copied = assigns(:cable_type)
    assert_equal @resource.conductor_material, copied.conductor_material
    assert_equal @resource.detail.neutral_csa, copied.detail.neutral_csa
  end

  test "accredited user cannot copy from a cable type in another project" do
    sign_in_and_set_project @accredited_user, @project
    get :new, params: new_params.merge(copy_from_id: @other_resource.id)
    assert_forbidden
  end

  # Electrical::CableTypeDetail's own neutral_csa/earth_csa have no
  # equivalent on Instrument::CableTypeDetail - copying from a mismatched
  # discipline module must leave the destination's own blank detail alone,
  # not guess at a mapping (same "don't guess" principle
  # Copyable.find_catalog_match uses).
  test "copying from a cable type of a different discipline module leaves the new detail blank" do
    sign_in_and_set_project @accredited_user, @project
    instrument_discipline = @project.disciplines.find_by(code: "J")
    instrument_source = create(:instrument_cable_type, discipline: instrument_discipline)
    get :new, params: new_params.merge(copy_from_id: instrument_source.id)
    assert_response :success
    copied = assigns(:cable_type)
    assert_instance_of Electrical::CableTypeDetail, copied.detail
    assert_nil copied.detail.neutral_csa
  end

  private

    # Set the expected params for a valid resource create
    def create_params
      { cable_type:
        {
        primary_role: "power_distribution",
        conductor_material: "Cu",
        csa: 4.0,
        groups: 3,
        construction: 'core',
        insulation: "XLPE",
        bedding: "PVC",
        armour: "SWA",
        sheath: "PVC",
        temperature_rating: "75˚C",
        voltage_rating: "600/1000V",
        bedding_od: 12.5,
        overall_od: 17.2,
        detail_attributes: {
          neutral_csa: 4.0,
          earth_csa: 2.5
        }
        }
      }
    end

    # No read only attributes
    def update_params
      create_params
    end

    # Set one invalid resource param for tests
    def invalid_param
      { cable_type: { conductor_material: "Au" } }
    end

    # Nominate an attribute to get changed during update tests
    def update_attribute_name
      :groups
    end

    # Nominate a valid value to update the attribute to
    def updated_attribute_value
      4
    end
end
