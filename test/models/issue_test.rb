require "test_helper"
require "helpers/test_setup_helpers"
require "helpers/model_test_macros"
class IssueTest < ActiveSupport::TestCase
  include TestSetupHelpers
  include ModelTestMacros

  def setup
    @project = create(:project, title: "Issue Model Test")
    @discipline = @project.disciplines.find_by(name: "Electrical") || @project.disciplines.first
    setup_model_specific_data
  end

  def setup_model_specific_data
    @dt = create(:doc_type, discipline: @discipline, code: "DOC", name: "Test Issue Type")
    @document = create(:document, doc_type: @dt)
    @resource = create(:issue, document: @document)
    # Insert model specific test setup here, including relationships with other models.
    # E.g. setup electrical_demand for electrical models.
  end

  test_ransackable_search(:reason)
  test_ransackable_association_search(:document, :title)

  test "document must be present" do
    @resource.document = nil
    refute @resource.valid?
    assert_includes @resource.errors[:document], I18n.t("errors.messages.required")
  end

  test "revision_code must be present" do
    @resource.revision_code = nil
    refute @resource.valid?
    assert_includes @resource.errors[:revision_code], I18n.t("errors.messages.blank")
  end

  test "reason must be present" do
    @resource.reason = nil
    refute @resource.valid?
    assert_includes @resource.errors[:reason], I18n.t("errors.messages.blank")
  end

  test "file must be present on create when the document's doc type uses file storage" do
    file_doc_type = create(:doc_type, discipline: @discipline, storage_type: :file)
    document = create(:document, doc_type: file_doc_type)
    issue = build(:issue, document: document)

    refute issue.valid?
    assert_includes issue.errors[:file], I18n.t("errors.messages.blank")
  end

  test "file is not required when the document's doc type uses data_snapshot storage" do
    issue = build(:issue, document: @document)
    assert issue.valid?
  end

  test "revision_code must not be too long" do
    @resource.revision_code = "a" * 11
    refute @resource.valid?
    assert_includes @resource.errors[:revision_code], I18n.t("errors.messages.too_long", count: 10)
  end

  test "reason must not be too long" do
    @resource.reason = "a" * 51
    refute @resource.valid?
    assert_includes @resource.errors[:reason], I18n.t("errors.messages.too_long", count: 50)
  end

  test "effective_workflow is the milestone's standard workflow when no override is set" do
    assert_equal @resource.compliance_strategy_step.workflow, @resource.effective_workflow
  end

  test "effective_workflow is the override when one is set" do
    override = create(:workflow, project: @project, variant_reason: "Needs a bespoke review path")
    @resource.workflow = override
    assert_equal override, @resource.effective_workflow
  end

  test "workflow override must belong to the issue's own project" do
    other_project = create(:project)
    other_workflow = create(:workflow, project: other_project, variant_reason: "Other project's variant")
    @resource.workflow = other_workflow
    refute @resource.valid?
    assert_includes @resource.errors[:workflow_id],
      I18n.t("activerecord.errors.custom.cross_scope_reference", scope_name: Project.model_name.human)
  end

  test "workflow override from the issue's own project is valid" do
    own_workflow = create(:workflow, project: @project, variant_reason: "Needs a bespoke review path")
    @resource.workflow = own_workflow
    assert @resource.valid?
  end

  test "workflow override can be changed before the issue has started progressing" do
    own_workflow = create(:workflow, project: @project, variant_reason: "First variant")
    @resource.update!(workflow: own_workflow)
    other_workflow = create(:workflow, project: @project, variant_reason: "Second variant")
    @resource.workflow = other_workflow
    assert @resource.valid?
  end

  test "workflow override cannot be changed once the issue has started progressing" do
    initial_stage = @resource.current_stage
    transition = create(:workflow_transition, from_stage: initial_stage)
    create(:workflow_transition_event, issuable: @resource, transition: transition)

    own_workflow = create(:workflow, project: @project, variant_reason: "Needs a bespoke review path")
    @resource.workflow = own_workflow
    refute @resource.valid?
    assert_includes @resource.errors[:workflow_id],
      I18n.t("activerecord.errors.models.issue.attributes.workflow_id.locked_after_start")
  end

  test "workflow_override_candidates is empty without a milestone" do
    # compliance_strategy_step_id is attr_readonly - can't be nilled out on
    # an already-persisted issue, so this uses a fresh, unsaved one instead.
    blank_issue = Issue.new(document: @document)
    assert_empty blank_issue.workflow_override_candidates
  end

  test "workflow_complete? is false while the current stage still has somewhere to go" do
    create(:workflow_transition, from_stage: @resource.current_stage)
    refute @resource.workflow_complete?
  end

  test "workflow_complete? is true once the current stage has no outgoing transitions" do
    assert @resource.current_stage.terminal?
    assert @resource.workflow_complete?
  end

  test "workflow_complete? is false for an issue with no current_stage at all" do
    blank_issue = Issue.new(document: @document)
    refute blank_issue.workflow_complete?
  end

  test "workflow_override_candidates lists the issue's own project's workflows, clones of the standard first" do
    standard = @resource.compliance_strategy_step.workflow
    matching_clone = create(:workflow, project: @project, cloned_from: standard, variant_reason: "Matches")
    unrelated = create(:workflow, project: @project, variant_reason: "Unrelated")

    candidates = @resource.workflow_override_candidates
    assert_includes candidates, matching_clone
    assert_includes candidates, unrelated
    assert_equal matching_clone, candidates.first
  end

end
