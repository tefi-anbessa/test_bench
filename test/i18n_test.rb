# frozen_string_literal: true

require "test_helper"
require "i18n/tasks"

# Checks the locale files with i18n-tasks (see config/i18n-tasks.yml).
# Unused keys and normalization aren't checked: keys built at runtime
# (t("...#{...}"), human_enum_name, generator-written keys) can't be found by
# scanning the code, and normalizing rewrites the files.
class I18nTest < ActiveSupport::TestCase
  def setup
    @i18n = I18n::Tasks::BaseTask.new
  end

  test "every locale has every key" do
    missing_keys = @i18n.missing_locale_forest
    assert_empty missing_keys,
      "Missing #{missing_keys.key_count} i18n keys, run `i18n-tasks missing` to show them"
  end

  test "every locale uses the same interpolations" do
    inconsistent = @i18n.inconsistent_interpolations_locale_forest
    assert_empty inconsistent,
      "#{inconsistent.key_count} i18n keys have inconsistent interpolations, " \
      "run `i18n-tasks check-consistent-interpolations` to show them"
  end
end
