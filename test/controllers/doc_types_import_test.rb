# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"

# Standalone import/bulk-copy-only controller test - deliberately not
# merged into DocTypesControllerTest (which owns its own hand-tuned setup
# for ordinary CRUD actions); see app/controllers/concerns/importable.rb
# and copyable_resource.rb for the actions under test. Backloaded onto an
# existing, hand-written model, not generator-produced (see
# .claude/plans/backload-copy-import.md). Includes TestSetupHelpers
# directly, not ControllerTestHelper - that concern's own generic CRUD
# tests (test_admin_can_destroy etc.) would also get pulled in and fail,
# since its #resource_class derivation
# (`self.class.name.sub('ControllerTest', '')`) assumes every including
# class is named "...ControllerTest", which this one, by the generator's
# own naming convention (model_class_name.pluralize + "ImportTest"), is
# not - confirmed the hard way, a latent bug in
# import_controller_test.rb.erb's own template, never caught because
# --import has never been run for a real model before this.
class DocTypesImportTest < ActionController::TestCase
  tests DocTypesController
  include Devise::Test::ControllerHelpers
  include TestSetupHelpers

  setup do
    @nesting = :discipline
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
    setup_accredited_users(:data_controller)
    @accredited_user.grant(:designer, @discipline)
    # Bulk-copy's source side needs a role on the OTHER project too (see
    # DisciplineResourcePolicy#copy_from?) - granted directly on
    # @accredited_user rather than a separate "both projects" user, since
    # this file is only about import/copy, not least-privilege coverage.
    @accredited_user.grant(:data_controller, @other_discipline)
    @strategy = create(:compliance_strategy, code: "STD")
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  def csv_upload
    fixture_file_upload(Rails.root.join("test/fixtures/files/import/doc_types.csv"), "text/csv")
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
    assert_equal "doc_types", batch.importer_key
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

  test "copy candidates lists doc types of the chosen source discipline" do
    other_doc_type = create(:doc_type, discipline: @other_discipline, compliance_strategy: @strategy)
    sign_in_and_set_project(@accredited_user, @project)
    get :copy, params: { discipline_id: @discipline.id, source_discipline_id: @other_discipline.id }
    assert_response :success
    assert_includes assigns(:candidates), other_doc_type
  end

  test "accredited user can bulk copy a selected doc type from another project" do
    other_doc_type = create(:doc_type, discipline: @other_discipline, compliance_strategy: @strategy)
    sign_in_and_set_project(@accredited_user, @project)
    assert_difference("DocType.count", 1) do
      post :create_copies, params: { discipline_id: @discipline.id,
        source_discipline_id: @other_discipline.id, resource_ids: [other_doc_type.id] }
    end
    assert_redirected_to discipline_doc_types_path(@discipline)
    created = DocType.where(discipline: @discipline).order(:id).last
    assert_equal other_doc_type.name, created.name
    assert_equal @strategy, created.compliance_strategy
  end
end
