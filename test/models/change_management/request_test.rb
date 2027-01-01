require "test_helper"
require "helpers/model_test_macros"
# require "helpers/model_test_patterns"
module ChangeManagement
  class RequestTest < ActiveSupport::TestCase
    include ModelTestMacros
    # include ModelTestPatterns

    def setup
      @project = create(:project)
      @resource = create(:change_management_request)
      # Insert model specific test setup here, including relationships with other models.
      # E.g. setup electrical_demand for electrical models.
    end

    test_ransackable_search(:title)
    test_ransackable_association_search(:project, :title)

    test "title must be present" do
      @resource.title = nil
      refute @resource.valid?
      assert_includes @resource.errors[:title], I18n.t("errors.messages.blank")
    end

  test "title should not be too long" do
    @resource.title = "a" * 256
    refute @resource.valid?
    assert_includes @resource.errors[:title], I18n.t("errors.messages.too_long", count: 255)
  end

    test "project must be present" do
      new_request = build(:change_management_request, project: nil)
      refute new_request.valid?
      assert_includes new_request.errors[:project], I18n.t("errors.messages.required")
    end

    test "reason must be present" do
      @resource.reason = nil
      refute @resource.valid?
      assert_includes @resource.errors[:reason], I18n.t("errors.messages.blank")
    end

    test "summary must be present" do
      @resource.summary = nil
      refute @resource.valid?
      assert_includes @resource.errors[:summary], I18n.t("errors.messages.blank")
    end
    
    test "duration must be present" do
      @resource.duration = nil
      refute @resource.valid?
      assert_includes @resource.errors[:duration], I18n.t("errors.messages.blank")
    end

    test "project_id is read-only after creation" do
      assert_raises(ActiveRecord::ReadonlyAttributeError) do
        @resource.update(project_id: create(:project).id)
      end
    end

    test "serial is read-only after creation" do
      assert_raises(ActiveRecord::ReadonlyAttributeError) do
        @resource.update(serial: 999)
      end
    end

    # === workflow default assignment (WorkflowProgressable) ===
    # The factory supplies its own self-contained workflow by default
    # (same idiom as change_management_proposal's own factory) - these
    # exercise Request#set_default_workflow itself, so they override it
    # back to nil to see what the real (non-factory) auto-assignment does.

    test "workflow defaults to the standard seeded Change Request Intake workflow when none is set" do
      standard = create(:workflow, code: ChangeManagement::Request::STANDARD_WORKFLOW_CODE, project: nil)
      pending_stage = create(:workflow_stage, workflow: standard, initial: true)
      new_request = build(:change_management_request, workflow: nil)

      assert new_request.valid?
      assert_equal standard, new_request.workflow
      assert_equal pending_stage, new_request.current_stage
    end

    test "workflow prefers the project's own clone of the standard workflow over the global one" do
      standard = create(:workflow, code: ChangeManagement::Request::STANDARD_WORKFLOW_CODE, project: nil)
      create(:workflow_stage, workflow: standard, initial: true)
      clone = create(:workflow, project: @project, cloned_from_id: standard.id, variant_reason: "Needs a bespoke review path")
      create(:workflow_stage, workflow: clone, initial: true)
      new_request = build(:change_management_request, project: @project, workflow: nil)

      assert new_request.valid?
      assert_equal clone, new_request.workflow
    end

    test "workflow stays blank (and invalid) when no standard workflow has been seeded at all" do
      new_request = build(:change_management_request, workflow: nil)
      refute new_request.valid?
      assert_includes new_request.errors[:workflow], I18n.t("errors.messages.required")
    end

    # === creates_resource_path (WorkflowProgressable#workflow_action) ===
    # See ChangeManagement::Proposal#completes_parent_transition for the
    # other half - actually completing this transition once a Proposal
    # is created via the form this path leads to.

    test "creates_resource_path resolves the new Proposal form for the approve-to-proposal transition" do
      approved_stage = create(:workflow_stage, workflow: @resource.workflow, code: "approved")
      transition = create(:workflow_transition, from_stage: @resource.current_stage, to_stage: approved_stage,
        code: "approve_to_proposal")

      assert_equal(
        Rails.application.routes.url_helpers.new_project_change_management_proposal_path(
          @resource.project, request_id: @resource.id, locale: I18n.locale),
        @resource.creates_resource_path(transition))
    end

    test "creates_resource_path returns nil for an ordinary transition" do
      rejected_stage = create(:workflow_stage, workflow: @resource.workflow, code: "rejected")
      transition = create(:workflow_transition, from_stage: @resource.current_stage, to_stage: rejected_stage,
        code: "reject")

      assert_nil @resource.creates_resource_path(transition)
    end

    test "label and long_label use the project's label separator" do
      @resource.project.update!(label_separator: "/")
      assert_equal "CR/#{@resource.serial}", @resource.label
      assert_equal "#{@resource.project.label}/CR/#{@resource.serial}", @resource.long_label
    end
  end
end
