require "test_helper"

class WorkflowTransitionEventTest < ActiveSupport::TestCase
  def setup
    @issue = create(:issue)
    @from_stage = @issue.current_stage
    @to_stage = create(:workflow_stage, workflow: @from_stage.workflow)
    @transition = create(:workflow_transition, from_stage: @from_stage, to_stage: @to_stage)
    @user = create(:user)
  end

  test "valid when the transition's from_stage matches the issuable's current stage" do
    event = build(:workflow_transition_event, transition: @transition, issuable: @issue, user: @user)
    assert event.valid?
  end

  test "invalid when the transition's from_stage does not match the issuable's current stage" do
    other_stage = create(:workflow_stage, workflow: @from_stage.workflow)
    mismatched_transition = create(:workflow_transition, from_stage: other_stage, to_stage: @to_stage)
    event = build(:workflow_transition_event, transition: mismatched_transition, issuable: @issue, user: @user)
    refute event.valid?
    assert_includes event.errors[:transition], I18n.t("errors.messages.invalid")
  end

  test "comment is required when the transition demands one" do
    @transition.update!(comment_required: true)
    event = build(:workflow_transition_event, transition: @transition, issuable: @issue, user: @user, comment: nil)
    refute event.valid?
    assert_includes event.errors[:comment], I18n.t("errors.messages.blank")
  end

  test "comment is optional when the transition does not demand one" do
    event = build(:workflow_transition_event, transition: @transition, issuable: @issue, user: @user, comment: nil)
    assert event.valid?
  end

  test "cannot be destroyed once created" do
    event = create(:workflow_transition_event, transition: @transition, issuable: @issue, user: @user)
    refute event.destroy
    assert Workflows::TransitionEvent.exists?(event.id)
  end
end
