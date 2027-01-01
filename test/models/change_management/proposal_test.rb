require "test_helper"
require "helpers/nested_resource_model_tests"
require "helpers/model_test_macros"
module ChangeManagement
  class ProposalTest < ActiveSupport::TestCase
    include NestedResourceModelTests
    include ModelTestMacros

    def setup
      setup_common_test_data
      setup_model_specific_data
    end

    def setup_model_specific_data
      request = create(:change_management_request, project: @project)
      @resource = create(:change_management_proposal, request: request)
    end

    test_required_associations(:request, :discipline, :workflow)
    test_unique_fields(:request)
    test_ransackable_search(:description)
    test_ransackable_association_search(:request, :title)

    # Insert model specific tests here.

    test "rejects a request belonging to a different project" do
      # request_id is attr_readonly - only exercisable on a not-yet-
      # persisted record, since Rails raises immediately on any attempt
      # to reassign a readonly attribute on an already-persisted one.
      # Built normally first (the factory's own after(:build) keeps
      # request/project consistent), then deliberately mismatched.
      proposal = build(:change_management_proposal, project: @project)
      proposal.request = create(:change_management_request)
      refute proposal.valid?
      assert_includes proposal.errors[:request], I18n.t("activerecord.errors.custom.cross_scope_reference",
        scope_name: Project.model_name.human)
    end

    test "defaults current_stage to the workflow's initial stage" do
      assert_equal @resource.workflow.initial_stage, @resource.current_stage
    end

    test "label and long_label refer back to the originating request's serial, not the proposal's own id" do
      @resource.project.update!(label_separator: "/")
      assert_equal "CP/#{@resource.request.serial}", @resource.label
      assert_equal "#{@resource.project.label}/CP/#{@resource.request.serial}", @resource.long_label
    end

    test "request/discipline/project are immutable once persisted" do
      other_request = create(:change_management_request, project: @project)
      assert_raises(ActiveRecord::ReadonlyAttributeError) { @resource.request = other_request }
    end

    # Coverage for CompletesParentTransition (see its own comment) -
    # exercised directly at the model level, not through
    # ProposalsController, to prove it fires for any path that creates
    # a Proposal, not just that one controller action.
    test "creating a proposal completes its originating request's approve-to-proposal transition" do
      intake = create(:workflow)
      pending = create(:workflow_stage, workflow: intake, initial: true)
      approved = create(:workflow_stage, workflow: intake, code: "approved")
      transition = create(:workflow_transition, from_stage: pending, to_stage: approved,
        name: "Approved to raise a Proposal", code: "approve_to_proposal")
      request = create(:change_management_request, project: @project, workflow: intake)
      actor = create(:user)

      Current.user = actor
      create(:change_management_proposal, request: request, project: @project)
      Current.user = nil

      assert_equal approved, request.reload.current_stage
      event = request.transition_events.last
      assert_equal transition, event.transition
      assert_equal actor, event.user
    end

    # A Request whose current stage has no matching transition at all
    # (e.g. the plain factory default used throughout this suite, with
    # no transitions whatsoever) shouldn't raise, and shouldn't touch
    # the request either.
    test "creating a proposal doesn't raise or touch the request when its current stage has no matching transition" do
      request = create(:change_management_request, project: @project)
      original_stage = request.current_stage

      assert_nothing_raised do
        create(:change_management_proposal, request: request, project: @project)
      end
      assert_equal original_stage, request.reload.current_stage
    end

    # === creates_resource_path (WorkflowProgressable#workflow_action) ===
    # See ChangeManagement::Order#completes_parent_transition for the
    # other half - actually completing this transition once an Order is
    # created via the form this path leads to. Mirrors
    # request_test.rb's own pair of tests for the Request->Proposal
    # transition.

    test "creates_resource_path resolves the new Order form for the approve-to-order transition" do
      order_raised_stage = create(:workflow_stage, workflow: @resource.workflow, code: "order_raised")
      transition = create(:workflow_transition, from_stage: @resource.current_stage, to_stage: order_raised_stage,
        code: "approve_to_order")

      assert_equal(
        Rails.application.routes.url_helpers.new_project_change_management_order_path(
          @resource.project, proposal_id: @resource.id, locale: I18n.locale),
        @resource.creates_resource_path(transition))
    end

    test "creates_resource_path returns nil for an ordinary transition" do
      rejected_stage = create(:workflow_stage, workflow: @resource.workflow, code: "rejected")
      transition = create(:workflow_transition, from_stage: @resource.current_stage, to_stage: rejected_stage,
        code: "reject")

      assert_nil @resource.creates_resource_path(transition)
    end
  end
end
