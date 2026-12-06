# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
class Workflows::TransitionsControllerTest < ActionController::TestCase
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers

  setup do
    setup_projects_and_users
    set_current_project(@project)

    # Scoped specifically to @project - adding/editing a *global*
    # workflow's transitions is global-admin-only; a project's own
    # data_controller only gets to manage transitions on its own clones.
    @data_controller = create(:user)
    @data_controller.grant(:data_controller, @project)

    @workflow = create(:workflow)
    @from_stage = create(:workflow_stage, workflow: @workflow)
    @to_stage = create(:workflow_stage, workflow: @workflow)
    @transition = create(:workflow_transition, from_stage: @from_stage, to_stage: @to_stage)

    @clone = @workflow.clone_for(@project, code: "variant_1", variant_reason: "Needs a bespoke review path")
    @clone_from_stage = @clone.stages.find_by(name: @from_stage.name)
    @clone_to_stage = @clone.stages.find_by(name: @to_stage.name)
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  test "team member cannot access new form" do
    sign_in @team_member
    get :new, params: { workflow_id: @workflow.id }
    assert_forbidden
  end

  test "a project's own data_controller cannot access the new form or create a transition on a global workflow" do
    sign_in @data_controller
    get :new, params: { workflow_id: @workflow.id }
    assert_forbidden

    assert_no_difference("Workflows::Transition.count") do
      post :create, params: { workflow_id: @workflow.id,
        workflows_transition: { name: "Approve", from_stage_id: @from_stage.id, to_stage_id: @to_stage.id } }
    end
    assert_forbidden
  end

  test "admin can access the new form and create a transition on a global workflow" do
    sign_in @admin
    get :new, params: { workflow_id: @workflow.id }
    assert_response :success

    assert_difference("Workflows::Transition.count", 1) do
      post :create, params: { workflow_id: @workflow.id,
        workflows_transition: { name: "Approve", from_stage_id: @from_stage.id, to_stage_id: @to_stage.id } }
    end
    assert_redirected_to @workflow
  end

  test "a project's own data_controller can access the new form and create a transition on its own project-owned clone" do
    sign_in @data_controller
    get :new, params: { workflow_id: @clone.id }
    assert_response :success

    assert_difference("Workflows::Transition.count", 1) do
      post :create, params: { workflow_id: @clone.id,
        workflows_transition: { name: "Approve", from_stage_id: @clone_from_stage.id, to_stage_id: @clone_to_stage.id } }
    end
    assert_redirected_to @clone
  end

  test "accredited data_controller cannot access edit form on a global workflow (admin-only)" do
    sign_in @data_controller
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
