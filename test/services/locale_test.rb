require "test_helper"

class LocaleTest < ActiveSupport::TestCase
  test "full_locales excludes region variants" do
    assert_includes Locale.full_locales, :en
    refute_includes Locale.full_locales, :"en-AU"
  end

  test "full_locales includes every other configured locale" do
    assert_equal I18n.available_locales.reject { |l| l.to_s.include?("-") }.sort,
      Locale.full_locales.sort
  end
end
