require "test_helper"
require "helpers/nested_resource_model_tests"
require "helpers/model_test_macros"
module ChangeManagement
  class OrderTest < ActiveSupport::TestCase
    include NestedResourceModelTests
    include ModelTestMacros

    def setup
      setup_common_test_data
      setup_model_specific_data
    end

    def setup_model_specific_data
      request = create(:change_management_request, project: @project)
      proposal = create(:change_management_proposal, request: request)
      @resource = create(:change_management_order, proposal: proposal)
    end

    test_required_associations(:proposal, :workflow)
    test_unique_fields(:proposal)

    # Insert model specific tests here.

    test "rejects a proposal belonging to a different project" do
      # proposal_id is attr_readonly - only exercisable on a not-yet-
      # persisted record, same reasoning as Proposal's own test. Built
      # normally first, then deliberately mismatched.
      order = build(:change_management_order, project: @project)
      order.proposal = create(:change_management_proposal)
      refute order.valid?
      assert_includes order.errors[:proposal], I18n.t("activerecord.errors.custom.cross_scope_reference",
        scope_name: Project.model_name.human)
    end

    test "defaults current_stage to the workflow's initial stage" do
      assert_equal @resource.workflow.initial_stage, @resource.current_stage
    end

    test "discipline and request delegate to the originating proposal" do
      assert_equal @resource.proposal.discipline, @resource.discipline
      assert_equal @resource.proposal.request, @resource.request
    end

    test "copies the proposal's affected documents at creation, independently editable afterward" do
      request = create(:change_management_request, project: @project)
      proposal = create(:change_management_proposal, request: request)
      document = create(:document, discipline: proposal.discipline)
      proposal.documents << document

      order = create(:change_management_order, proposal: proposal)
      assert_includes order.documents, document

      order.documents.delete(document)
      assert_not_includes order.reload.documents, document
      assert_includes proposal.reload.documents, document
    end
  end
end
