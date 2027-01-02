require "test_helper"

class NavigationHelperTest < ActionView::TestCase
  include BootstrapIconsHelper
  include BootstrapIconHelper
  include Ransack::Helpers::FormHelper

  test "search_button renders a submit button with a translated title and label" do
    I18n.available_locales.each do |locale|
      I18n.with_locale(locale) do
        render html: form_with(url: "/search") { |f| search_button(f) }
        text = I18n.t('actions.search')
        assert_select "button[type=submit][title=?][aria-label=?]", text, text
        assert_select "button.btn.btn-outline-primary.btn-sm.mb-1 svg"
      end
    end
  end

  test "enum_search_select lists translated labels with stored values, blank showing the attribute name" do
    I18n.with_locale(:th) do
      render html: search_form_for(Project.ransack, url: "/search") { |f| enum_search_select(f, Project, :frequency) }
      label = Project.human_attribute_name(:frequency)
      assert_select "select[name='q[frequency_eq]'][aria-label=?]", label do
        assert_select "option[value='']", text: label
        Project.enum_search_options(:frequency).each do |text, value|
          assert_select "option[value=?]", value.to_s, text: text
        end
      end
    end
  end

  test "enum_search_select marks the current search value as selected" do
    render html: search_form_for(Project.ransack(frequency_eq: 2), url: "/search") { |f| enum_search_select(f, Project, :frequency) }
    assert_select "option[selected][value='2']"
  end

  test "association_search_select lists records by label and value, blank showing the associated model name" do
    project = create(:project)
    disciplines = project.disciplines.order(:sort_order)
    render html: search_form_for(Document.ransack, url: "/search") { |f|
      association_search_select(f, Document, :discipline, disciplines, value: :code, label: :display_name)
    }
    assert_select "select[name='q[discipline_code_eq]']" do
      assert_select "option[value='']", text: Discipline.model_name.human
      disciplines.each { |d| assert_select "option[value=?]", d.code, text: d.display_name }
    end
  end

  test "export_button offers one sheet, or one sheet per group-by column" do
    render html: export_button(record: Electrical::Motor.new, path_for: ->(group_by) { "/export?group_by=#{group_by}" })
    assert_select "ul.dropdown-menu a", count: 1 + Electrical::Motor.export_group_by_keys.size
    assert_select "a[href='/export?group_by=']", text: I18n.t("exports.menu.one_sheet")
    Electrical::Motor.export_group_by_keys.each do |key|
      assert_select "a[href='/export?group_by=#{key}']",
        text: I18n.t("exports.menu.group_by", column: Electrical::Motor.human_attribute_name(key))
    end
  end

  test "export_button is a plain button for a model with no group-by columns" do
    Location.stubs(:export_group_by_keys).returns([])
    render html: export_button(record: Location.new, path_for: ->(_group_by) { "/export" })
    assert_select "ul.dropdown-menu", count: 0
    assert_select "a[href='/export']"
  end

  test "search_button accepts other button classes" do
    render html: form_with(url: "/search") { |f| search_button(f, classes: "btn btn-primary btn-sm") }
    assert_select "button[class='btn btn-primary btn-sm']"
  end
end
