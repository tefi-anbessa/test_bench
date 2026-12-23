# frozen_string_literal: true
require "test_helper"
require Rails.root.join("lib", "generators", "project_assistant", "shared", "generator_injection_helper").to_s

# Extracted out of ImportGenerator (see import_generator.rb and the
# "Extract shared generator-injection helpers" note in
# .claude/plans/copy-facility.md) so CopyGenerator can reuse the exact same
# regex-injection machinery. Tested here in isolation, independent of
# either generator, since it has no import/copy-specific content of its
# own - only the block_lines/actions callers pass in vary.
class GeneratorInjectionHelperTest < ActiveSupport::TestCase
  include ProjectAssistant::Shared::GeneratorInjectionHelper

  IMPORT_BLOCK = ["collection do", "  get :import", "  post :import, action: :create_import", "end"].freeze

  test "rewrite_routes_section inserts the block into an existing resources do...end" do
    section = <<~RUBY
      resources :disciplines, shallow: true, only: [] do
        resources :locations
      end
    RUBY

    rewritten, matched = rewrite_routes_section(section, "locations", IMPORT_BLOCK)

    assert matched
    assert_includes rewritten, "resources :locations do\n"
    assert_includes rewritten, "    get :import\n"
    assert_includes rewritten, "    post :import, action: :create_import\n"
  end

  test "rewrite_routes_section builds a fresh block for a bare resources line" do
    section = "  resources :locations, :source_formats\n"

    rewritten, matched = rewrite_routes_section(section, "locations", IMPORT_BLOCK)

    assert matched
    assert_includes rewritten, "resources :source_formats\n"
    assert_includes rewritten, "resources :locations do\n"
    assert_includes rewritten, "    get :import\n"
    assert_includes rewritten, "  end\n"
  end

  test "rewrite_routes_section returns unmatched when the plural isn't found at all" do
    section = "  resources :source_formats\n"

    rewritten, matched = rewrite_routes_section(section, "locations", IMPORT_BLOCK)

    refute matched
    assert_equal section, rewritten
  end

  test "rewrite_routes_section works against this app's real routes.rb discipline nested section" do
    content = File.read(Rails.root.join("config", "routes.rb"))
    section = content[/^\s*resources :disciplines, shallow: true, only: \[\] do\b.*?^\s*end # discipline nested routes\s*$/m]
    refute_nil section, "Expected to find the discipline nested routes section"

    _, matched = rewrite_routes_section(section, "tags", IMPORT_BLOCK)

    assert matched, "Expected to recognize the real resources :tags shape"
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
end
