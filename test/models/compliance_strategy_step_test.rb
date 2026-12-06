require "test_helper"

class ComplianceStrategyStepTest < ActiveSupport::TestCase
  def setup
    @workflow = create(:workflow)
    create(:workflow_stage, workflow: @workflow, initial: true)
    @step = create(:compliance_strategy_step, workflow: @workflow)
  end

  test "name must be present" do
    @step.name = nil
    refute @step.valid?
    assert_includes @step.errors[:name], I18n.t("errors.messages.blank")
  end

  test "name must not be too long" do
    @step.name = "a" * 51
    refute @step.valid?
    assert_includes @step.errors[:name], I18n.t("errors.messages.too_long", count: 50)
  end

  test "position must be present" do
    @step.position = nil
    refute @step.valid?
    assert_includes @step.errors[:position], I18n.t("errors.messages.blank")
  end

  test "position must be unique within the same compliance strategy" do
    other = build(:compliance_strategy_step, compliance_strategy: @step.compliance_strategy, position: @step.position)
    refute other.valid?
    assert_includes other.errors[:position], I18n.t("errors.messages.taken")
  end

  test "position can repeat across different compliance strategies" do
    other = build(:compliance_strategy_step, position: @step.position)
    assert other.valid?
  end
end
