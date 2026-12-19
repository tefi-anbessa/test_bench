require "test_helper"

class WorkflowTransitionEventTest < ActiveSupport::TestCase
  def setup
    @issue = create(:issue)
    @from_stage = @issue.current_stage
    @to_stage = create(:workflow_stage, workflow: @from_stage.workflow)
    @transition = create(:workflow_transition, from_stage: @from_stage, to_stage: @to_stage)
    @user = create(:user)
  end

  # A bare create(:workflow_transition_event) pairs the factory's own
  # independent transition/issuable defaults, which don't share a stage -
  # so "other" is instead a second self-consistent transition/issuable
  # pair, built the same way this test's own setup builds @transition/@issue.
  def other_transition_event
    other_issue = create(:issue)
    other_from_stage = other_issue.current_stage
    other_to_stage = create(:workflow_stage, workflow: other_from_stage.workflow)
    other_transition = create(:workflow_transition, from_stage: other_from_stage, to_stage: other_to_stage)
    create(:workflow_transition_event, transition: other_transition, issuable: other_issue, user: create(:user))
  end

  test "ransackable_attributes search actually filters results" do
    event = create(:workflow_transition_event, transition: @transition, issuable: @issue, user: @user,
      comment: "Ransack Search Probe")
    other = other_transition_event

    result = Workflows::TransitionEvent.ransack(comment_eq: "Ransack Search Probe").result

    assert_includes result, event
    refute_includes result, other
  end

  test "ransackable_associations search through user actually filters results" do
    @user.update!(job_title: "Ransack Search Probe")
    event = create(:workflow_transition_event, transition: @transition, issuable: @issue, user: @user)
    other = other_transition_event

    result = Workflows::TransitionEvent.ransack(user_job_title_eq: "Ransack Search Probe").result

    assert_includes result, event
    refute_includes result, other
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
