# frozen_string_literal: true
require "test_helper"
require Rails.root.join("lib", "generators", "project_assistant", "shared", "generator_injection_helper").to_s

# The shared generator-injection helpers (see
# lib/generators/project_assistant/shared/generator_injection_helper.rb),
# tested in isolation from the generators that use them.
class GeneratorInjectionHelperTest < ActiveSupport::TestCase
  include ProjectAssistant::Shared::GeneratorInjectionHelper

  test "add_route_concern adds the concern to a bare resources line" do
    rewritten, matched = add_route_concern("  resources :locations\n", "locations", :importable)

    assert matched
    assert_equal "  resources :locations, concerns: :importable\n", rewritten
  end

  test "add_route_concern keeps options and a block opener" do
    section = <<~ROUTES
      resources :locations, shallow: true do
        get :extra
      end
    ROUTES

    rewritten, matched = add_route_concern(section, "locations", :importable)

    assert matched
    assert_includes rewritten, "resources :locations, shallow: true, concerns: :importable do\n"
    assert_includes rewritten, "  get :extra\n"
  end

  test "add_route_concern extends an existing concerns option" do
    single, = add_route_concern("resources :locations, concerns: :versionable\n", "locations", :importable)
    assert_equal "resources :locations, concerns: %i[versionable importable]\n", single

    list, = add_route_concern("resources :locations, concerns: %i[versionable copyable]\n", "locations", :importable)
    assert_equal "resources :locations, concerns: %i[versionable copyable importable]\n", list
  end

  test "add_route_concern leaves a line that already has the concern unchanged" do
    section = "resources :locations, concerns: %i[importable versionable]\n"

    rewritten, matched = add_route_concern(section, "locations", :importable)

    assert matched
    assert_equal section, rewritten
  end

  test "add_route_concern splits the resource out of a combined line" do
    rewritten, matched = add_route_concern("  resources :documents, :locations, only: [:index]\n", "locations", :importable)

    assert matched
    assert_equal "  resources :documents, only: [:index]\n  resources :locations, only: [:index], concerns: :importable\n", rewritten
  end

  test "add_route_concern won't split a combined line with a block" do
    section = "resources :documents, :locations do\nend\n"

    rewritten, matched = add_route_concern(section, "locations", :importable)

    refute matched
    assert_equal section, rewritten
  end

  test "add_route_concern returns unmatched when the plural isn't found at all" do
    section = "  resources :source_formats\n"

    rewritten, matched = add_route_concern(section, "locations", :importable)

    refute matched
    assert_equal section, rewritten
  end

  test "routes_section and add_route_concern work against this app's real routes.rb" do
    content = File.read(Rails.root.join("config", "routes.rb"))
    %w[project discipline].each do |context|
      section = routes_section(content, context)
      refute_nil section, "Expected to find the #{context} nested routes section"
      _, matched = add_route_concern(section, "tags", :importable)
      assert matched, "Expected to recognize resources :tags in the #{context} section"
    end
  end

  test "extend_before_action extends an existing %i[] only clause in place" do
    content = "before_action :set_discipline, only: %i[show edit]\n"

    new_content, extended = extend_before_action(content, "set_discipline", %w[copy create_copies])

    assert extended
    assert_includes new_content, "only: %i[show edit copy create_copies]"
  end

  test "extend_before_action extends an existing [:a, :b] only clause in place" do
    content = "before_action :set_discipline, only: [:show, :edit]\n"

    new_content, extended = extend_before_action(content, "set_discipline", %w[copy create_copies])

    assert extended
    assert_includes new_content, "only: [:show, :edit, :copy, :create_copies]"
  end

  test "extend_before_action leaves a before_action with no :only clause untouched" do
    content = "before_action :authenticate_user!\n"

    new_content, extended = extend_before_action(content, "authenticate_user!", %w[copy create_copies])

    assert extended
    assert_equal content, new_content
  end

  test "extend_before_action never duplicates an existing registration" do
    content = "before_action :set_discipline, only: %i[copy create_copies]\n"

    new_content, extended = extend_before_action(content, "set_discipline", %w[copy create_copies])

    assert extended
    assert_equal 1, new_content.scan("before_action :set_discipline").size
  end

  test "extend_before_action returns not-found when the method isn't registered at all" do
    content = "before_action :authenticate_user!\n"

    _, extended = extend_before_action(content, "set_discipline", %w[copy create_copies])

    refute extended
  end

  test "pad_lines prefixes every non-blank line, leaving blank lines alone" do
    text = "a\n\nb\n"

    assert_equal "  a\n\n  b\n", pad_lines(text, "  ")
  end

  test "abort_with raises when there are errors, and is silent otherwise" do
    assert_raises(Thor::Error) { abort_with(["boom"]) }
    assert_nil abort_with([])
  end

  private

    # abort_with calls say_status (a Thor::Shell method on the real
    # generator) - stubbed here since this test mixes in the module alone.
    def say_status(*)
    end
  test "insert_before_index_buttons_marker puts the erb above the marker, at its indentation" do
    content = "<div>\n          <%# Index action buttons - generator insertion point %>\n</div>\n"

    rewritten, found = insert_before_index_buttons_marker(content, "<%= import_button %>\n")

    assert found
    assert_equal "<div>\n          <%= import_button %>\n          <%# Index action buttons - generator insertion point %>\n</div>\n", rewritten
  end

  test "insert_before_index_buttons_marker leaves content without the marker alone" do
    rewritten, found = insert_before_index_buttons_marker("<div></div>\n", "<%= import_button %>\n")

    refute found
    assert_equal "<div></div>\n", rewritten
  end
end
