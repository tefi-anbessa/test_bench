# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
class Workflows::TransitionsControllerTest < ActionController::TestCase
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers

  setup do
    setup_projects_and_users
    set_current_project(@project)

    @accredited_user = create(:user)
    @accredited_user.grant(:data_controller)

    @workflow = create(:workflow)
    @from_stage = create(:workflow_stage, workflow: @workflow)
    @to_stage = create(:workflow_stage, workflow: @workflow)
    @transition = create(:workflow_transition, from_stage: @from_stage, to_stage: @to_stage)
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  test "team member cannot access new form" do
    sign_in @team_member
    get :new, params: { workflow_id: @workflow.id }
    assert_forbidden
  end

  test "accredited data_controller can create a transition" do
    sign_in @accredited_user
    assert_difference("Workflows::Transition.count", 1) do
      post :create, params: { workflow_id: @workflow.id,
        workflows_transition: { name: "Approve", from_stage_id: @from_stage.id, to_stage_id: @to_stage.id } }
    end
    assert_redirected_to @workflow
  end

  test "accredited data_controller cannot access edit form (admin-only)" do
    sign_in @accredited_user
    get :edit, params: { id: @transition.id }
    assert_forbidden
  end

  test "admin can update and destroy a transition" do
    sign_in @admin
    patch :update, params: { id: @transition.id, workflows_transition: { name: "Renamed" } }
    assert_equal "Renamed", @transition.reload.name
    assert_redirected_to @workflow

    assert_difference("Workflows::Transition.count", -1) do
      delete :destroy, params: { id: @transition.id }
    end
    assert_redirected_to @workflow
  end
end
