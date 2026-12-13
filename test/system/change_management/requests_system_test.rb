require "application_system_test_case"
module ChangeManagement
  class RequestsSystemTest < ApplicationSystemTestCase
    include Devise::Test::IntegrationHelpers
    include Warden::Test::Helpers
    include ActionView::Helpers::NumberHelper

    setup do
      setup_model_specific_data
    end

    def setup_model_specific_data
      # List fields that should appear in index.
      # The generator will include test for sort link header for each column,
      # and try to find an appropriate value field for the type.
      @index_fields = %w[]

      # List index fields that should have ransack search capability.
      # The generator will only test for "contains" fields (_cont).
      # Don't include numeric or date fields, add model specific tests for these later in this file.
      @search_fields = %w[]

      # List all fields that should appear in show (should be all)
      @show_fields = %w[]

      # List all fields that should appear in forms (should be all)
      @form_fields = %w[]
    end

    # Regression test for a bug in app/helpers/navigation_helper.rb's
    # version_path_for/restore_version_path_for: polymorphic_path(record,
    # action: ...) always builds the *plural* route-key-based helper name
    # for any action other than "new" (Rails' own
    # ActionDispatch::Routing::PolymorphicRoutes::HelperMethodBuilder.build),
    # but every show_version/restore_version route in this app (a `member
    # do ... end` block) is named with the model's *singular* route key -
    # e.g. restore_version_change_management_request, never
    # restore_version_change_management_requests. The mismatch only
    # surfaces once a genuinely historical version is rendered (a version
    # with a later one superseding it - see
    # PaperTrailHistory#snapshot_as_of), which is also the only path that
    # renders the restore button at all - so it went uncaught everywhere
    # in the app (confirmed: the same crash reproduces for Tag and
    # Electrical::Demand, not just this model), since
    # ActionController::TestCase doesn't render views by default.
    test "viewing and restoring a past version of a request" do
      create(:swatch, name: "app_theme")
      project = create(:project)
      admin = create(:user, :admin)
      request = create(:change_management_request, project: project)

      with_versioning do
        request.update!(summary: "First revision")
        request.update!(summary: "Second revision")
      end
      # The oldest version - genuinely historical, since a later one
      # supersedes it - is the one case that renders the restore button
      # (see PaperTrailHistory#snapshot_as_of). snapshot_as_of(version)
      # is the state immediately AFTER that version was applied, so the
      # oldest version's own snapshot is "First revision", not the
      # original (pre-tracking) summary.
      oldest_version = request.versions.first

      sign_in admin
      ApplicationController.any_instance.stubs(:current_project).returns(project)
      visit change_management_request_path(request)

      # The collapsible header is a styled div (role="button"), not a
      # real <a>/<button> element - click_on wouldn't match it.
      find("#request_versions_header").click
      # Both versions can render the exact same formatted timestamp text
      # (sub-second creation, no finer granularity in the :default format)
      # - match by href, not visible text, to reliably hit the oldest one
      # specifically, not whichever happens to come first in the DOM.
      find("a[href='#{version_change_management_request_path(request, version_id: oldest_version.id)}']").click

      assert_current_path version_change_management_request_path(request, version_id: oldest_version.id)
      assert_selector ".alert-warning"
      assert_text "First revision"

      accept_confirm { click_button I18n.t("actions.restore") }

      assert_current_path change_management_request_path(request)
      assert_equal "First revision", request.reload.summary
    end
  end
end
