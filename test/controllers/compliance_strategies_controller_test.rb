# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
class ComplianceStrategiesControllerTest < ActionController::TestCase
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers

  setup do
    setup_projects_and_users
    set_current_project(@project)

    @accredited_user = create(:user)
    @accredited_user.grant(:data_controller)

    @compliance_strategy = create(:compliance_strategy)
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  test "unauthenticated users are redirected to sign in" do
    get :index
    assert_unauthenticated
  end

  test "any user can access index and show" do
    sign_in @regular_user
    get :index
    assert_response :success
    get :show, params: { id: @compliance_strategy.id }
    assert_response :success
  end

  test "team member cannot access new form" do
    sign_in @team_member
    get :new
    assert_forbidden
  end

  test "a data_controller cannot create - ComplianceStrategy has no clone exception, it's global-admin-only" do
    sign_in @accredited_user
    assert_no_difference("ComplianceStrategy.count") do
      post :create, params: { compliance_strategy: { name: "Standard Design Document", code: "standard_design_document" } }
    end
    assert_forbidden
  end

  test "admin can create" do
    sign_in @admin
    assert_difference("ComplianceStrategy.count", 1) do
      post :create, params: { compliance_strategy: { name: "Standard Design Document", code: "standard_design_document" } }
    end
    assert_redirected_to ComplianceStrategy.last
  end

  test "admin can update and destroy, while unlocked" do
    sign_in @admin
    patch :update, params: { id: @compliance_strategy.id, compliance_strategy: { name: "Renamed" } }
    assert_equal "Renamed", @compliance_strategy.reload.name
    assert_redirected_to @compliance_strategy

    assert_difference("ComplianceStrategy.count", -1) do
      delete :destroy, params: { id: @compliance_strategy.id }
    end
    assert_redirected_to compliance_strategies_path
  end

  test "admin cannot edit or destroy once locked" do
    create(:doc_type, compliance_strategy: @compliance_strategy)
    sign_in @admin
    get :edit, params: { id: @compliance_strategy.id }
    assert_forbidden

    assert_no_difference("ComplianceStrategy.count") do
      delete :destroy, params: { id: @compliance_strategy.id }
    end
    assert_forbidden
  end
end
