# frozen_string_literal: true
require "helpers/controller_test_helper"
module ChangeManagement
  class ProposalsControllerTest < ActionController::TestCase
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
      # own discipline to edit) - see ProposalPolicyTest for the actual
      # create-vs-edit split, tested properly there instead.
      @accredited_user = create(:user)
      @accredited_user.grant(:project_manager, @project)
      @accredited_user_other_project = create(:user)
      @accredited_user_other_project.grant(:project_manager, @other_project)

      # Set up in and out of scope instances of proposal
      @resource = create(:change_management_proposal, project: @project)
      @other_resource = create(:change_management_proposal, project: @other_project)
      @discipline = @resource.discipline
      @accredited_user.grant(:designer, @discipline)

      @new_request = create(:change_management_request, project: @project)
      @new_workflow = Workflow.create!(name: "Test Workflow", code: "test_workflow_#{SecureRandom.hex(4)}").tap do |wf|
        wf.stages.create!(name: "Start", position: 0, initial: true)
      end
    end

    private

      # Set the expected params for a valid resource
      def create_params
        { project_id: @project.id,
          change_management_proposal: {
            description: "Test description",
            cost_benefit_analysis: "Test cost benefit",
            risk_assessment: "Test risk",
            engineering_design: "Test design",
            request_id: @new_request.id,
            discipline_id: @discipline.id,
            workflow_id: @new_workflow.id
          }
        }
      end

      def update_params
        { project_id: @project.id,
          change_management_proposal: {
            description: "Updated description",
            cost_benefit_analysis: "Updated cost benefit",
            risk_assessment: "Updated risk",
            engineering_design: "Updated design"
          }
        }
      end

      # Set invalid resource param for tests. discipline_id/request_id
      # are attr_readonly - not usable here, since Rails raises
      # immediately on any attempt to reassign one on an already-
      # persisted record, before validation even runs. workflow_id is
      # required but not readonly.
      def invalid_param
        { change_management_proposal: { workflow_id: nil } }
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
