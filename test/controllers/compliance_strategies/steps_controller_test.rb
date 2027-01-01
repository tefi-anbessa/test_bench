# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
class ComplianceStrategies::StepsControllerTest < ActionController::TestCase
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers

  setup do
    setup_projects_and_users
    set_current_project(@project)

    @accredited_user = create(:user)
    @accredited_user.grant(:data_controller)

    @compliance_strategy = create(:compliance_strategy)
    @step = create(:compliance_strategy_step, compliance_strategy: @compliance_strategy)
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  test "team member cannot access new form" do
    sign_in @team_member
    get :new, params: { compliance_strategy_id: @compliance_strategy.id }
    assert_forbidden
  end

  test "a data_controller cannot create a step - ComplianceStrategy has no clone exception, it's global-admin-only" do
    sign_in @accredited_user
    workflow = create(:workflow)
    assert_no_difference("ComplianceStrategies::Step.count") do
      post :create, params: { compliance_strategy_id: @compliance_strategy.id,
        compliance_strategies_step: { name: "Issued for Approval", position: 2, workflow_id: workflow.id } }
    end
    assert_forbidden
  end

  test "admin can create a step" do
    sign_in @admin
    workflow = create(:workflow)
    assert_difference("ComplianceStrategies::Step.count", 1) do
      post :create, params: { compliance_strategy_id: @compliance_strategy.id,
        compliance_strategies_step: { name: "Issued for Approval", position: @step.position + 1, workflow_id: workflow.id } }
    end
    assert_redirected_to @compliance_strategy
  end

  test "admin can update and destroy a step, while unlocked" do
    sign_in @admin
    patch :update, params: { id: @step.id, compliance_strategies_step: { name: "Renamed" } }
    assert_equal "Renamed", @step.reload.name
    assert_redirected_to @compliance_strategy

    assert_difference("ComplianceStrategies::Step.count", -1) do
      delete :destroy, params: { id: @step.id }
    end
    assert_redirected_to @compliance_strategy
  end

  test "admin cannot edit or destroy a step once the strategy is locked" do
    create(:doc_type, compliance_strategy: @compliance_strategy)
    sign_in @admin
    get :edit, params: { id: @step.id }
    assert_forbidden
  end
end
