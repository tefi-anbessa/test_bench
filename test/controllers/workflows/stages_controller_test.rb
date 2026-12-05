# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
class Workflows::StagesControllerTest < ActionController::TestCase
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers

  setup do
    setup_projects_and_users
    set_current_project(@project)

    @accredited_user = create(:user)
    @accredited_user.grant(:data_controller)

    @workflow = create(:workflow)
    @stage = create(:workflow_stage, workflow: @workflow)
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  test "team member cannot access new form" do
    sign_in @team_member
    get :new, params: { workflow_id: @workflow.id }
    assert_forbidden
  end

  test "accredited data_controller can create a stage" do
    sign_in @accredited_user
    assert_difference("Workflows::Stage.count", 1) do
      post :create, params: { workflow_id: @workflow.id,
        workflows_stage: { name: "Checking", position: 1, required_role: "checker" } }
    end
    assert_redirected_to @workflow
  end

  test "accredited data_controller cannot access edit form (admin-only)" do
    sign_in @accredited_user
    get :edit, params: { id: @stage.id }
    assert_forbidden
  end

  test "admin can update and destroy a stage" do
    sign_in @admin
    patch :update, params: { id: @stage.id, workflows_stage: { name: "Renamed" } }
    assert_equal "Renamed", @stage.reload.name
    assert_redirected_to @workflow

    assert_difference("Workflows::Stage.count", -1) do
      delete :destroy, params: { id: @stage.id }
    end
    assert_redirected_to @workflow
  end
end
