# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
class WorkflowsControllerTest < ActionController::TestCase
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers

  setup do
    setup_projects_and_users
    set_current_project(@project)

    # Scoped specifically to @project - cloning is the only capability a
    # data_controller retains (see docs/ROLES_AND_PERMISSIONS.md's
    # Workflow and ComplianceStrategy section); creating/editing the
    # shared global catalog is global-admin-only.
    @data_controller = create(:user)
    @data_controller.grant(:data_controller, @project)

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

  test "a project's own data_controller cannot access the new form (global-admin-only)" do
    sign_in @data_controller
    get :new
    assert_forbidden
  end

  test "admin can access new form and create" do
    sign_in @admin
    get :new
    assert_response :success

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

  test "a project's own data_controller cannot create a global workflow" do
    sign_in @data_controller
    assert_no_difference("Workflow.count") do
      post :create, params: { workflow: { name: "Test Workflow", code: "test_workflow_3" } }
    end
    assert_forbidden
  end

  test "a project's own data_controller cannot access edit form on a global workflow" do
    sign_in @data_controller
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

  test "a project's own data_controller can clone a standard workflow into that project" do
    create(:workflow_stage, workflow: @workflow, initial: true, required_role: "designer")
    sign_in @data_controller
    assert_difference("Workflow.count", 1) do
      post :clone_to_project, params: {
        id: @workflow.id, project_id: @project.id,
        code: "#{@workflow.code}_variant_1", variant_reason: "Needs a bespoke review path"
      }
    end
    clone = Workflow.last
    assert_equal @project, clone.project
    assert_equal "#{@workflow.code}_variant_1", clone.code
    assert_equal @workflow, clone.cloned_from
    assert_redirected_to clone
  end

  test "a data_controller of a different project cannot clone into this project" do
    create(:workflow_stage, workflow: @workflow, initial: true, required_role: "designer")
    other_data_controller = create(:user)
    other_data_controller.grant(:data_controller, @other_project)
    sign_in other_data_controller
    assert_no_difference("Workflow.count") do
      post :clone_to_project, params: {
        id: @workflow.id, project_id: @project.id,
        code: "#{@workflow.code}_variant_1", variant_reason: "Needs a bespoke review path"
      }
    end
    assert_forbidden
  end

  test "cloning without a variant_reason re-renders the show page with errors, creating nothing" do
    create(:workflow_stage, workflow: @workflow, initial: true, required_role: "designer")
    sign_in @data_controller
    assert_no_difference("Workflow.count") do
      post :clone_to_project, params: {
        id: @workflow.id, project_id: @project.id,
        code: "#{@workflow.code}_variant_1", variant_reason: ""
      }
    end
    assert_response :unprocessable_content
  end

  test "clone_to_project suggests a default code when none is submitted" do
    create(:workflow_stage, workflow: @workflow, initial: true, required_role: "designer")
    sign_in @data_controller
    post :clone_to_project, params: {
      id: @workflow.id, project_id: @project.id, variant_reason: "Needs a bespoke review path"
    }
    assert_equal "#{@workflow.code}_variant_1", Workflow.last.code
  end

  test "a project's own data_controller can edit and rename its own project-owned clone" do
    clone = @workflow.clone_for(@project, code: "variant_1", variant_reason: "Needs a bespoke review path")
    sign_in @data_controller
    patch :update, params: { id: clone.id, workflow: { name: "Renamed Variant" } }
    assert_equal "Renamed Variant", clone.reload.name
    assert_redirected_to clone
  end

  test "a data_controller of a different project cannot edit this project's clone" do
    clone = @workflow.clone_for(@project, code: "variant_1", variant_reason: "Needs a bespoke review path")
    other_data_controller = create(:user)
    other_data_controller.grant(:data_controller, @other_project)
    sign_in other_data_controller
    patch :update, params: { id: clone.id, workflow: { name: "Renamed Variant" } }
    assert_forbidden
  end
end
