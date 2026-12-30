require "test_helper"

class NavigationHelperTest < ActionView::TestCase
  include BootstrapIconsHelper
  include BootstrapIconHelper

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

  test "search_button accepts other button classes" do
    render html: form_with(url: "/search") { |f| search_button(f, classes: "btn btn-primary btn-sm") }
    assert_select "button[class='btn btn-primary btn-sm']"
  end
end
