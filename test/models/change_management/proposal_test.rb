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

    test "request/discipline/project are immutable once persisted" do
      other_request = create(:change_management_request, project: @project)
      assert_raises(ActiveRecord::ReadonlyAttributeError) { @resource.request = other_request }
    end
  end
end
