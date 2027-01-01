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
    test_ransackable_search(:description)
    test_ransackable_association_search(:proposal, :description)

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

    test "label and long_label refer back to the originating request's serial, not the order's own id" do
      @resource.project.update!(label_separator: "/")
      assert_equal "CO/#{@resource.request.serial}", @resource.label
      assert_equal "#{@resource.project.label}/CO/#{@resource.request.serial}", @resource.long_label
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

    # Coverage for CompletesParentTransition - mirrors
    # proposal_test.rb's own pair of tests for the Request->Proposal
    # transition. Exercised directly at the model level, not through
    # OrdersController, to prove it fires for any path that creates an
    # Order, not just that one controller action.
    test "creating an order completes its originating proposal's approve-to-order transition" do
      review = create(:workflow)
      submitted = create(:workflow_stage, workflow: review, initial: true)
      approved = create(:workflow_stage, workflow: review, code: "approved")
      transition = create(:workflow_transition, from_stage: submitted, to_stage: approved,
        name: "Approved to raise an Order", code: "approve_to_order")
      request = create(:change_management_request, project: @project)
      proposal = create(:change_management_proposal, request: request, project: @project, workflow: review)
      actor = create(:user)

      Current.user = actor
      create(:change_management_order, proposal: proposal, project: @project)
      Current.user = nil

      assert_equal approved, proposal.reload.current_stage
      event = proposal.transition_events.last
      assert_equal transition, event.transition
      assert_equal actor, event.user
    end

    # A Proposal whose current stage has no matching transition at all
    # (e.g. the plain factory default used throughout this suite, with
    # no transitions whatsoever) shouldn't raise, and shouldn't touch
    # the proposal either.
    test "creating an order doesn't raise or touch the proposal when its current stage has no matching transition" do
      request = create(:change_management_request, project: @project)
      proposal = create(:change_management_proposal, request: request, project: @project)
      original_stage = proposal.current_stage

      assert_nothing_raised do
        create(:change_management_order, proposal: proposal, project: @project)
      end
      assert_equal original_stage, proposal.reload.current_stage
    end
  end
end
