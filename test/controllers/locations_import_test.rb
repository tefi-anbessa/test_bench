# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"

# Standalone import-only controller test - deliberately not merged into
# LocationsControllerTest (which owns its own hand-tuned setup for
# ordinary CRUD actions); see app/controllers/concerns/importable.rb for
# the two actions under test. Backloaded onto an existing, hand-written
# model, not generator-produced (see
# .claude/plans/backload-copy-import.md). Includes TestSetupHelpers
# directly, not ControllerTestHelper - see doc_types_import_test.rb's own
# comment for why. Location is :project-nested with no discipline at all
# (see app/models/location.rb's own comment), so there's no bulk-copy
# coverage here the way DocTypesImportTest has - just import.
class LocationsImportTest < ActionController::TestCase
  tests LocationsController
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers

  setup do
    @nesting = :project
    setup_projects_and_users

    # Location has a single required role (Location.required_role) -
    # grant it directly, mirroring LocationsControllerTest's own setup.
    @accredited_user = create(:user)
    @accredited_user.grant(Location.required_role, @project)
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  def csv_upload
    fixture_file_upload(Rails.root.join("test/fixtures/files/import/locations.csv"), "text/csv")
  end

  test "accredited user can reach the project-wide import form" do
    sign_in_and_set_project(@accredited_user, @project)
    get :import, params: { project_id: @project.id }
    assert_response :success
  end

  test "user without the required role cannot reach the import form" do
    sign_in_and_set_project(@team_member, @project)
    get :import, params: { project_id: @project.id }
    assert_response :forbidden
  end

  test "project-wide upload creates a batch with no discipline set" do
    sign_in_and_set_project(@accredited_user, @project)
    assert_difference("Import::Batch.count", 1) do
      post :create_import, params: { project_id: @project.id, file: csv_upload }
    end
    batch = Import::Batch.last
    assert_equal @accredited_user, batch.user
    assert_nil batch.discipline
    assert_equal "locations", batch.importer_key
    assert_redirected_to import_batch_path(batch)
  end
end
