require "test_helper"

class ProjectsHelperTest < ActionView::TestCase
  test "project_setting_display quotes separators and keeps their spaces visible" do
    assert_equal "\"-\"", project_setting_display("-")
    assert_equal "\":\u00A0\"", project_setting_display(": ")
    assert_equal "\"\u00A0\u00A0\"", project_setting_display("  ")
  end

  test "project_setting_display shows an empty separator as None and numbers as they are" do
    assert_equal I18n.t("form.none"), project_setting_display("")
    assert_equal "4", project_setting_display(4)
  end

  test "project_setting_options label the radio buttons the same way" do
    assert_equal [["\"-\"", "-"], [I18n.t("form.none"), ""]], project_setting_options(:tag_prefix_separator)
    assert_equal (1..6).map { |n| [n.to_s, n] }, project_setting_options(:tag_serial_digits)
  end
end
