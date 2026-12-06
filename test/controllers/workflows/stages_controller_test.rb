# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
class Workflows::StagesControllerTest < ActionController::TestCase
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers

  setup do
    setup_projects_and_users
    set_current_project(@project)

    # Scoped specifically to @project - adding/editing a *global*
    # workflow's stages is global-admin-only; a project's own
    # data_controller only gets to manage stages on its own clones.
    @data_controller = create(:user)
    @data_controller.grant(:data_controller, @project)

    @workflow = create(:workflow)
    @stage = create(:workflow_stage, workflow: @workflow)

    @clone = @workflow.clone_for(@project, code: "variant_1", variant_reason: "Needs a bespoke review path")
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  test "team member cannot access new form" do
    sign_in @team_member
    get :new, params: { workflow_id: @workflow.id }
    assert_forbidden
  end

  test "a project's own data_controller cannot create a stage on a global workflow" do
    sign_in @data_controller
    assert_no_difference("Workflows::Stage.count") do
      post :create, params: { workflow_id: @workflow.id,
        workflows_stage: { name: "Checking", position: 1, required_role: "checker" } }
    end
    assert_forbidden
  end

  test "admin can create a stage on a global workflow" do
    sign_in @admin
    assert_difference("Workflows::Stage.count", 1) do
      post :create, params: { workflow_id: @workflow.id,
        workflows_stage: { name: "Checking", position: 1, required_role: "checker" } }
    end
    assert_redirected_to @workflow
  end

  test "a project's own data_controller can create a stage on its own project-owned clone" do
    sign_in @data_controller
    assert_difference("Workflows::Stage.count", 1) do
      post :create, params: { workflow_id: @clone.id,
        workflows_stage: { name: "Checking", position: 2, required_role: "checker" } }
    end
    assert_redirected_to @clone
  end

  test "accredited data_controller cannot access edit form on a global workflow (admin-only)" do
    sign_in @data_controller
    get :edit, params: { id: @stage.id }
    assert_forbidden
  end

  test "a project's own data_controller can access the edit form for its own project-owned clone's stage" do
    clone_stage = @clone.stages.first
    sign_in @data_controller
    get :edit, params: { id: clone_stage.id }
    assert_response :success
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
