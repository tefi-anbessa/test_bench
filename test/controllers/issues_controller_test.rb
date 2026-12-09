# frozen_string_literal: true
require "test_helper"
require "helpers/controller_test_helper"
class IssuesControllerTest < ActionController::TestCase
  include Devise::Test::ControllerHelpers
  include ControllerTestHelper

  setup do
    @nesting = :document
    setup_projects_and_users # In test/helpers/test_setup_helpers.rb
    setup_disciplines(name: "Electrical")
    setup_accredited_users(:designer)   

    # Set up in and out of scope instances of issue
    @source_format = create(:source_format)
    @dt = create(:doc_type, discipline: @discipline)
    @document = create(:document, doc_type: @dt)
    @milestone = create(:compliance_strategy_step, compliance_strategy: @dt.compliance_strategy)
    @resource = create(:issue, document: @document, source_format: @source_format)
    # The compliance_strategy_step factory's default workflow is a single
    # stage with no outgoing transitions - immediately terminal under
    # Issue#workflow_complete?. Give @resource somewhere to go, so the
    # generic edit/update tests below exercise an issue still in progress,
    # not one already read-only (see IssuePolicyTest's dedicated
    # workflow_complete? test for that case).
    create(:workflow_transition, from_stage: @resource.current_stage,
      to_stage: create(:workflow_stage, workflow: @resource.effective_workflow))
    @other_dt = create(:doc_type, discipline: @other_discipline)
    @other_document = create(:document, doc_type: @other_dt)
    @other_resource = create(:issue, document: @other_document, source_format: @source_format)
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  # === Workflow transitions (see Versionable's sibling concern for the
  # equivalent version-history member actions; this is the same shape, for
  # Workflows::TransitionEvent instead) ===

  test "an accredited user can fire an available transition, advancing the issue's stage and recording an event" do
    # @resource.current_stage already has required_role: "designer" (the
    # workflow_stage factory's default), matching @accredited_user below.
    next_stage = create(:workflow_stage, workflow: @resource.current_stage.workflow)
    transition = create(:workflow_transition, from_stage: @resource.current_stage, to_stage: next_stage)
    sign_in_and_set_project(@accredited_user, @project)

    assert_difference("Workflows::TransitionEvent.count", 1) do
      post :perform_transition, params: { document_id: @document.id, id: @resource.id, transition_id: transition.id }
    end
    assert_equal next_stage, @resource.reload.current_stage
    assert_redirected_to @resource
    assert_equal I18n.t("flash.transition.notice", transition: transition.name), flash[:success]
  end

  test "a user without the transition's required role cannot fire it" do
    @resource.current_stage.update!(required_role: "checker")
    next_stage = create(:workflow_stage, workflow: @resource.current_stage.workflow)
    transition = create(:workflow_transition, from_stage: @resource.current_stage, to_stage: next_stage)
    sign_in_and_set_project(@accredited_user, @project) # only accredited as :designer

    assert_no_difference("Workflows::TransitionEvent.count") do
      post :perform_transition, params: { document_id: @document.id, id: @resource.id, transition_id: transition.id }
    end
    assert_response :forbidden
    assert_not_equal next_stage, @resource.reload.current_stage
  end

  test "firing a transition that isn't available from the issue's current stage is rejected" do
    unrelated_stage = create(:workflow_stage, workflow: @resource.current_stage.workflow)
    next_stage = create(:workflow_stage, workflow: @resource.current_stage.workflow)
    transition = create(:workflow_transition, from_stage: unrelated_stage, to_stage: next_stage)
    sign_in_and_set_project(@accredited_user, @project)

    assert_no_difference("Workflows::TransitionEvent.count") do
      post :perform_transition, params: { document_id: @document.id, id: @resource.id, transition_id: transition.id }
    end
    assert_response :conflict
  end

  test "firing a comment-required transition without a comment is rejected with a translated flash" do
    # @resource.current_stage already has required_role: "designer" (the
    # workflow_stage factory's default), matching @accredited_user below.
    next_stage = create(:workflow_stage, workflow: @resource.current_stage.workflow)
    transition = create(:workflow_transition, from_stage: @resource.current_stage, to_stage: next_stage,
      comment_required: true)
    sign_in_and_set_project(@accredited_user, @project)

    assert_no_difference("Workflows::TransitionEvent.count") do
      post :perform_transition, params: { document_id: @document.id, id: @resource.id, transition_id: transition.id }
    end
    assert_redirected_to @resource
    assert_equal I18n.t("flash.transition.alert_missing_comment", transition: transition.name), flash[:alert]
  end

  test "new defaults source_format to the Internal placeholder for a data_snapshot doc type" do
    internal = create(:source_format, title: "Internal")
    sign_in_and_set_project(@accredited_user, @project)

    get :new, params: { document_id: @document.id }

    assert_equal internal, assigns(:issue).source_format
  end

  test "new leaves source_format unset for a file doc type" do
    file_dt = create(:doc_type, discipline: @discipline, storage_type: :file)
    file_document = create(:document, doc_type: file_dt)
    create(:source_format, title: "Internal")
    sign_in_and_set_project(@accredited_user, @project)

    get :new, params: { document_id: file_document.id }

    assert_nil assigns(:issue).source_format
  end

  test "firing a transition for a data_snapshot doc type captures a snapshot, full only at the terminal transition" do
    stage2 = create(:workflow_stage, workflow: @resource.current_stage.workflow)
    stage3 = create(:workflow_stage, workflow: @resource.current_stage.workflow)
    transition1 = create(:workflow_transition, from_stage: @resource.current_stage, to_stage: stage2)
    transition2 = create(:workflow_transition, from_stage: stage2, to_stage: stage3)
    sign_in_and_set_project(@accredited_user, @project)

    assert_difference("DataSnapshot.count", 1) do
      post :perform_transition, params: { document_id: @document.id, id: @resource.id, transition_id: transition1.id }
    end
    event1 = @resource.reload.transition_events.order(:created_at).last
    refute event1.data_snapshot.full_snapshot?

    assert_difference("DataSnapshot.count", 1) do
      post :perform_transition, params: { document_id: @document.id, id: @resource.id, transition_id: transition2.id }
    end
    event2 = @resource.reload.transition_events.order(:created_at).last
    assert event2.data_snapshot.full_snapshot?
  end

  test "show_snapshot renders a transition event's reconstructed content" do
    transition = create(:workflow_transition, from_stage: @resource.current_stage,
      to_stage: create(:workflow_stage, workflow: @resource.current_stage.workflow))
    sign_in_and_set_project(@accredited_user, @project)
    post :perform_transition, params: { document_id: @document.id, id: @resource.id, transition_id: transition.id }
    event = @resource.reload.transition_events.order(:created_at).last

    get :show_snapshot, params: { id: @resource.id, event_id: event.id }

    assert_response :success
  end

  test "firing a transition for a file-storage doc type with a new upload attaches it and the issue's own current file" do
    file_dt = create(:doc_type, discipline: @discipline, storage_type: :file)
    file_document = create(:document, doc_type: file_dt)
    file_milestone = create(:compliance_strategy_step, compliance_strategy: file_dt.compliance_strategy)
    file_issue = create(:issue, document: file_document, compliance_strategy_step: file_milestone,
      file: fixture_file_upload(Rails.root.join("app/assets/images/HAL9000.jpg"), "image/jpeg"))
    next_stage = create(:workflow_stage, workflow: file_issue.current_stage.workflow)
    transition = create(:workflow_transition, from_stage: file_issue.current_stage, to_stage: next_stage)
    sign_in_and_set_project(@accredited_user, @project)

    assert_difference("DataSnapshot.count", 1) do
      post :perform_transition, params: { document_id: file_document.id, id: file_issue.id, transition_id: transition.id,
        snapshot_file: fixture_file_upload(Rails.root.join("app/assets/images/HAL9000.jpg"), "image/jpeg") }
    end
    event = file_issue.reload.transition_events.order(:created_at).last
    assert event.data_snapshot.file.attached?
    refute event.data_snapshot.file_unchanged?
    assert_equal event.data_snapshot.file.blob, file_issue.file.blob
  end

  test "firing a transition for a file-storage doc type with 'unchanged' confirmed references the existing file" do
    file_dt = create(:doc_type, discipline: @discipline, storage_type: :file)
    file_document = create(:document, doc_type: file_dt)
    file_milestone = create(:compliance_strategy_step, compliance_strategy: file_dt.compliance_strategy)
    file_issue = create(:issue, document: file_document, compliance_strategy_step: file_milestone,
      file: fixture_file_upload(Rails.root.join("app/assets/images/HAL9000.jpg"), "image/jpeg"))
    original_blob = file_issue.file.blob
    next_stage = create(:workflow_stage, workflow: file_issue.current_stage.workflow)
    transition = create(:workflow_transition, from_stage: file_issue.current_stage, to_stage: next_stage)
    sign_in_and_set_project(@accredited_user, @project)

    assert_difference("DataSnapshot.count", 1) do
      post :perform_transition, params: { document_id: file_document.id, id: file_issue.id, transition_id: transition.id,
        file_unchanged: "1" }
    end
    event = file_issue.reload.transition_events.order(:created_at).last
    assert event.data_snapshot.file_unchanged?
    assert_equal original_blob, event.data_snapshot.file.blob
    assert_equal original_blob, file_issue.file.blob
  end

  test "firing a transition for a file-storage doc type with neither an upload nor a confirmation is rejected" do
    file_dt = create(:doc_type, discipline: @discipline, storage_type: :file)
    file_document = create(:document, doc_type: file_dt)
    file_milestone = create(:compliance_strategy_step, compliance_strategy: file_dt.compliance_strategy)
    file_issue = create(:issue, document: file_document, compliance_strategy_step: file_milestone,
      file: fixture_file_upload(Rails.root.join("app/assets/images/HAL9000.jpg"), "image/jpeg"))
    next_stage = create(:workflow_stage, workflow: file_issue.current_stage.workflow)
    transition = create(:workflow_transition, from_stage: file_issue.current_stage, to_stage: next_stage)
    sign_in_and_set_project(@accredited_user, @project)

    assert_no_difference(["Workflows::TransitionEvent.count", "DataSnapshot.count"]) do
      post :perform_transition, params: { document_id: file_document.id, id: file_issue.id, transition_id: transition.id }
    end
    assert_equal I18n.t("flash.transition.alert_missing_file_decision", transition: transition.name), flash[:alert]
    assert_not_equal next_stage, file_issue.reload.current_stage
  end

  # === Milestone default, workflow override (see .claude/plans/workflow-engine.md) ===

  test "the new form prefills the milestone after the one most recently used on this document" do
    second_step = create(:compliance_strategy_step, compliance_strategy: @dt.compliance_strategy,
      position: @milestone.position + 1, workflow: @milestone.workflow)
    create(:issue, document: @document, compliance_strategy_step: @milestone)

    sign_in_and_set_project(@accredited_user, @project)
    get :new, params: { document_id: @document.id }
    assert_equal second_step, assigns(:issue).compliance_strategy_step
  end

  test "a project_admin can set the per-issue workflow override on create" do
    override_workflow = create(:workflow, project: @project, variant_reason: "Needs a bespoke review path")
    sign_in_and_set_project(@project_admin, @project)

    assert_difference("Issue.count", 1) do
      post :create, params: { document_id: @document.id, issue: {
        revision_code: "OV-1", reason: "Test", compliance_strategy_step_id: @milestone.id, workflow_id: override_workflow.id
      } }
    end
    assert_equal override_workflow, Issue.last.workflow
  end

  test "an ordinary designer's submitted workflow_id override is silently ignored" do
    override_workflow = create(:workflow, project: @project, variant_reason: "Needs a bespoke review path")
    sign_in_and_set_project(@accredited_user, @project)

    assert_difference("Issue.count", 1) do
      post :create, params: { document_id: @document.id, issue: {
        revision_code: "OV-2", reason: "Test", compliance_strategy_step_id: @milestone.id, workflow_id: override_workflow.id
      } }
    end
    assert_nil Issue.last.workflow
  end

  test "creating an issue for a file-storage doc type requires an uploaded file" do
    file_dt = create(:doc_type, discipline: @discipline, storage_type: :file)
    file_document = create(:document, doc_type: file_dt)
    file_milestone = create(:compliance_strategy_step, compliance_strategy: file_dt.compliance_strategy)
    sign_in_and_set_project(@accredited_user, @project)

    assert_no_difference("Issue.count") do
      post :create, params: { document_id: file_document.id, issue: {
        revision_code: "F-1", reason: "Test", compliance_strategy_step_id: file_milestone.id
      } }
    end

    assert_difference("Issue.count", 1) do
      post :create, params: { document_id: file_document.id, issue: {
        revision_code: "F-1", reason: "Test", compliance_strategy_step_id: file_milestone.id,
        file: fixture_file_upload(Rails.root.join("app/assets/images/HAL9000.jpg"), "image/jpeg")
      } }
    end
    assert Issue.last.file.attached?
  end

  private

    # Set the minimum required params for a valid resource
    def create_params
      { document_id: @document.id,
        issue: {
          revision_code: 'TEST-001',
          reason: 'Test issue',
          source_format_id: @source_format.id,
          compliance_strategy_step_id: @milestone.id
        }
      }
    end

    def update_params
        create_params
    end

    # Set invalid resource params for tests
    def invalid_param
      { issue: { revision_code: nil } }
    end

    # Nominate an attribute to get changed during update tests
    def update_attribute_name
      :reason
    end

    # Nominate a valid value to update the attribute to
    def updated_attribute_value
      "Updated reason"
    end
end