require "test_helper"

class ComplianceStrategyTest < ActiveSupport::TestCase
  def setup
    @strategy = create(:compliance_strategy)
  end

  test "display_name translates a strategy whose code has a translation" do
    @strategy.update!(code: "simple_review")
    assert_equal I18n.t("compliance_strategy.name.simple_review"), @strategy.display_name
  end

  test "display_name falls back to the stored name when there's no matching translation" do
    assert_equal @strategy.name, @strategy.display_name
  end
end
