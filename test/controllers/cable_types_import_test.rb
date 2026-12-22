# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"

# Standalone import/bulk-copy-only controller test - deliberately not
# merged into CableTypesControllerTest (which owns its own hand-tuned
# setup for ordinary CRUD actions); see app/controllers/concerns/importable.rb
# and copyable_resource.rb for the actions under test. Backloaded onto an
# existing, hand-written model, not generator-produced (see
# .claude/plans/backload-copy-import.md) - see DocTypesImportTest's own
# comment for why this includes TestSetupHelpers directly, not
# ControllerTestHelper.
class CableTypesImportTest < ActionController::TestCase
  tests CableTypesController
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers

  setup do
    @nesting = :discipline
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
    @accredited_user = create(:user)
    @accredited_user.grant(:custodian, @discipline)
    # Bulk-copy's source side needs a role on the OTHER project too (see
    # DisciplineResourcePolicy#copy_from?).
    @accredited_user.grant(:custodian, @other_discipline)
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  def csv_upload
    fixture_file_upload(Rails.root.join("test/fixtures/files/import/cable_types.csv"), "text/csv")
  end

  test "accredited user can reach the discipline-scoped import form" do
    sign_in_and_set_project(@accredited_user, @project)
    get :import, params: { discipline_id: @discipline.id }
    assert_response :success
  end

  test "team member without a role on the discipline cannot reach the import form" do
    sign_in_and_set_project(@team_member, @project)
    get :import, params: { discipline_id: @discipline.id }
    assert_response :forbidden
  end

  test "uploading a valid file creates a batch and redirects to it" do
    sign_in_and_set_project(@accredited_user, @project)
    assert_difference("Import::Batch.count", 1) do
      post :create_import, params: { discipline_id: @discipline.id, file: csv_upload }
    end
    batch = Import::Batch.last
    assert_equal @accredited_user, batch.user
    assert_equal @discipline, batch.discipline
    assert_equal "cable_types", batch.importer_key
    assert_redirected_to import_batch_path(batch)
  end

  # Bulk Copy Tests - see CopyableResource#copy_resource/#create_copies_resource.
  test "copy picker lists other projects but not the current one" do
    sign_in_and_set_project(@accredited_user, @project)
    get :copy, params: { discipline_id: @discipline.id }
    assert_response :success
    assert_includes assigns(:source_projects), @other_project
    refute_includes assigns(:source_projects), @project
  end

  test "copy candidates lists cable types of the chosen source discipline" do
    other_cable_type = create(:electrical_cable_type, discipline: @other_discipline)
    sign_in_and_set_project(@accredited_user, @project)
    get :copy, params: { discipline_id: @discipline.id, source_discipline_id: @other_discipline.id }
    assert_response :success
    assert_includes assigns(:candidates), other_cable_type
  end

  test "accredited user can bulk copy a selected cable type from another project" do
    other_cable_type = create(:electrical_cable_type, discipline: @other_discipline)
    sign_in_and_set_project(@accredited_user, @project)
    assert_difference("CableType.count", 1) do
      post :create_copies, params: { discipline_id: @discipline.id,
        source_discipline_id: @other_discipline.id, resource_ids: [other_cable_type.id] }
    end
    assert_redirected_to discipline_cable_types_path(@discipline)
    created = CableType.where(discipline: @discipline).order(:id).last
    assert_equal other_cable_type.conductor_material, created.conductor_material
    # Must be a fresh detail row, not the SOURCE's own (see
    # CopyableResource#after_bulk_copy_build_hook's own comment on this -
    # a real bug found and fixed while writing this test).
    refute_equal other_cable_type.detail.id, created.detail.id
    assert_equal other_cable_type.detail.neutral_csa, created.detail.neutral_csa
  end
end
