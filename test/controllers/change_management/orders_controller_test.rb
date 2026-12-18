# frozen_string_literal: true
require "helpers/controller_test_helper"
module ChangeManagement
  class OrdersControllerTest < ActionController::TestCase
    include Devise::Test::ControllerHelpers
    include ControllerTestHelper
    setup do
      @nesting = :project
      setup_projects_and_users
      # :project nesting has no single role convention the way
      # discipline-nested resources do - this controller test's generic
      # create/update/destroy actions all sign in as the one
      # @accredited_user, so it's granted both roles the real RBAC split
      # requires (:project_manager to create, :designer on the resource's
      # own discipline to edit) - see OrderPolicyTest for the actual
      # create-vs-edit split, tested properly there instead.
      @accredited_user = create(:user)
      @accredited_user.grant(:project_manager, @project)
      @accredited_user_other_project = create(:user)
      @accredited_user_other_project.grant(:project_manager, @other_project)

      # Set up in and out of scope instances of order
      @resource = create(:change_management_order, project: @project)
      @other_resource = create(:change_management_order, project: @other_project)
      @discipline = @resource.discipline
      @accredited_user.grant(:designer, @discipline)

      @new_proposal = create(:change_management_proposal, project: @project)
      @new_workflow = Workflow.create!(name: "Test Workflow", code: "test_workflow_#{SecureRandom.hex(4)}").tap do |wf|
        wf.stages.create!(name: "Start", position: 0, initial: true)
      end
    end

    # End-to-end coverage for CompletesParentTransition, through the
    # real HTTP path - see ChangeManagement::OrderTest for the more
    # direct, controller-independent coverage of the concern itself.
    # Mirrors ProposalsControllerTest's own analogous pair of tests.
    test "creating an order completes its originating proposal's approve-to-order transition" do
      review = create(:workflow)
      submitted = create(:workflow_stage, workflow: review, initial: true)
      approved = create(:workflow_stage, workflow: review, code: "approved")
      transition = create(:workflow_transition, from_stage: submitted, to_stage: approved,
        name: "Approved to raise an Order", code: "approve_to_order")
      proposal = create(:change_management_proposal, project: @project, workflow: review)

      sign_in_and_set_project @accredited_user, @project
      post :create, params: { project_id: @project.id,
        change_management_order: create_params[:change_management_order].merge(proposal_id: proposal.id) }

      assert_equal approved, proposal.reload.current_stage
      event = proposal.transition_events.last
      assert_equal transition, event.transition
      assert_equal @accredited_user, event.user
    end

    # A Proposal whose current stage has no matching transition at all
    # (e.g. the plain factory default used throughout this suite, with
    # no transitions whatsoever) shouldn't raise - the callback no-ops
    # instead of blowing up the create.
    test "creating an order doesn't raise when its proposal's current stage has no matching transition" do
      sign_in_and_set_project @accredited_user, @project
      assert_nothing_raised do
        post :create, params: { project_id: @project.id,
          change_management_order: create_params[:change_management_order].merge(proposal_id: @new_proposal.id) }
      end
    end

    private

      # Set the expected params for a valid resource
      def create_params
        { project_id: @project.id,
          change_management_order: {
            description: "Test description",
            proposal_id: @new_proposal.id,
            workflow_id: @new_workflow.id
          }
        }
      end

      def update_params
        { project_id: @project.id,
          change_management_order: {
            description: "Updated description"
          }
        }
      end

      # Set invalid resource param for tests. proposal_id is attr_readonly
      # (same reasoning as Proposal's own test) - workflow_id is required
      # but not readonly.
      def invalid_param
        { change_management_order: { workflow_id: nil } }
      end

      # Nominate an attribute to get changed during update tests.
      def update_attribute_name
        :description
      end

      # Nominate a valid value to update the attribute to, observe the correct type.
      def updated_attribute_value
        "new_value"
      end
  end
end
