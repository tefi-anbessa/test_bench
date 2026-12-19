require "test_helper"

class ComplianceStrategyTest < ActiveSupport::TestCase
  def setup
    @strategy = create(:compliance_strategy)
  end

  test "ransackable_attributes search actually filters results" do
    @strategy.update!(name: "Ransack Search Probe")
    other = create(:compliance_strategy)

    result = ComplianceStrategy.ransack(name_eq: "Ransack Search Probe").result

    assert_includes result, @strategy
    refute_includes result, other
  end

  test "display_name translates a strategy whose code has a translation" do
    @strategy.update!(code: "simple_review")
    assert_equal I18n.t("compliance_strategy.name.simple_review"), @strategy.display_name
  end

  test "display_name falls back to the stored name when there's no matching translation" do
    assert_equal @strategy.name, @strategy.display_name
  end
end
