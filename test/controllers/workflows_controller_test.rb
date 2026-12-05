# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
class WorkflowsControllerTest < ActionController::TestCase
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers

  setup do
    setup_projects_and_users
    set_current_project(@project)

    @accredited_user = create(:user)
    @accredited_user.grant(:data_controller)

    @workflow = create(:workflow)
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  test "unauthenticated users are redirected to sign in" do
    get :index
    assert_unauthenticated
  end

  test "any user can access index" do
    sign_in @regular_user
    get :index
    assert_response :success
  end

  test "any user can view resource details" do
    sign_in @regular_user
    get :show, params: { id: @workflow.id }
    assert_response :success
  end

  test "team member cannot access new form" do
    sign_in @team_member
    get :new
    assert_forbidden
  end

  test "accredited data_controller can access new form" do
    sign_in @accredited_user
    get :new
    assert_response :success
  end

  test "accredited data_controller can create" do
    sign_in @accredited_user
    assert_difference("Workflow.count", 1) do
      post :create, params: { workflow: { name: "Test Workflow", code: "test_workflow" } }
    end
    assert_redirected_to Workflow.last
  end

  test "team member cannot create" do
    sign_in @team_member
    assert_no_difference("Workflow.count") do
      post :create, params: { workflow: { name: "Test Workflow", code: "test_workflow_2" } }
    end
    assert_forbidden
  end

  test "accredited data_controller cannot access edit form (admin-only)" do
    sign_in @accredited_user
    get :edit, params: { id: @workflow.id }
    assert_forbidden
  end

  test "admin can access edit form and update" do
    sign_in @admin
    get :edit, params: { id: @workflow.id }
    assert_response :success

    patch :update, params: { id: @workflow.id, workflow: { name: "Renamed" } }
    assert_equal "Renamed", @workflow.reload.name
    assert_redirected_to @workflow
  end

  test "admin can destroy" do
    sign_in @admin
    assert_difference("Workflow.count", -1) do
      delete :destroy, params: { id: @workflow.id }
    end
    assert_redirected_to workflows_path
  end

  test "accredited data_controller can clone a standard workflow into a project" do
    create(:workflow_stage, workflow: @workflow, initial: true, required_role: "designer")
    sign_in @accredited_user
    assert_difference("Workflow.count", 1) do
      post :clone_to_project, params: { id: @workflow.id, project_id: @project.id }
    end
    clone = Workflow.last
    assert_equal @project, clone.project
    assert_equal @workflow.code, clone.code
    assert_redirected_to clone
  end
end
