# frozen_string_literal: true
require "test_helper"
require_relative "test_setup_helpers"
# This module provides common tests for tagable controllers.
# Include this in your controller test and all the test methods will run.
module TagableControllerTests
  extend ActiveSupport::Concern
  include TestSetupHelpers

  # Setup common to all tagable controllers
  def setup_tagables_controller_test
    setup_projects_and_users
    setup_disciplines(name: discipline_name_for_tagable_tests)
    setup_accredited_users
    # Set up existing tags with associated resources 
    # for index, show, edit, update, destroy tests
    # # Set up an unassigned tag for new and create tests
    setup_tags
    setup_tagable_resources
    # Bulk copy's source project/destination discipline are independent -
    # @accredited_user only has a role on @discipline (see
    # setup_accredited_users), which is enough for single-copy's same-
    # project tests but not for exercising a successful cross-project bulk
    # copy, which needs a role on both ends at once.
    @accredited_user_both_projects = create(:user)
    @accredited_user_both_projects.grant(:designer, @discipline)
    @accredited_user_both_projects.grant(:designer, @other_discipline)
    # Set a class name that is not the current resource class for testing type check
    @wrong_tagable_type = resource_class.name == "Electrical::Switchboard" ?
     "Electrical::Motor" : 
     "Electrical::Switchboard"
    @request.env["devise.mapping"] = Devise.mappings[:user]
  end

  # Common test patterns used for all tagable controller tests
  def test_common_setup_is_valid
    assert @project.valid?
    assert @project.persisted?
    assert @discipline.valid?
    assert @discipline.persisted?
    assert @admin.valid?
    assert @admin.persisted?
    assert @project_manager.valid?
    assert @project_manager.persisted?
    assert @team_member.valid?
    assert @team_member.persisted?
    assert @regular_user.valid?
    assert @regular_user.persisted?
    assert @accredited_user
    assert @accredited_user.persisted?
    assert @tag.valid?
    assert @tag.persisted?
    assert @unassigned_tag.valid?
    assert @unassigned_tag.persisted?
    assert @resource.valid?
    assert @resource.persisted?
    refute_equal @wrong_tagable_type, resource_class.name
  end

  def test_unauthenticated_users_are_redirected_to_sign_in
    get :index, params: { discipline_id: @discipline.id }
    assert_unauthenticated
  end

  def test_regular_user_cannot_access_index
    sign_in_and_set_project(@regular_user, @project)
    get :index, params: { discipline_id: @discipline.id }
    assert_conflict # out of scope
  end

  def test_team_member_can_access_index
    sign_in_and_set_project(@team_member, @project)
    get :index, params: { discipline_id: @discipline.id, tagable_type: tagable_type }
    assert_response :success
  end

  # Every ransackable enum filters on its stored value and sorts by label.
  # Signed in as the accredited user, who can reach every index (some need
  # more than a team member) - this tests search and sort, not access.
  def test_index_search_and_sort_on_enums
    sign_in_and_set_project(@accredited_user, @project)
    searchable_enums.each do |name|
      value = @resource.read_attribute_before_type_cast(name)
      %w[asc desc].each do |dir|
        get :index, params: { discipline_id: @discipline.id, tagable_type: tagable_type,
                              q: { "#{name}_eq" => value, s: "#{name} #{dir}" } }
        assert_response :success
        assert_includes assigns(:resources), @resource, "Expected #{name}_eq=#{value.inspect} to find the resource"
      end
    end
  end

  # Show Tests
  def test_user_cannot_view_resource_details_without_project_role
    sign_in_and_set_project(@regular_user, @project)
    get :show, params: { tag_id: @tag.id }
    # Raises conflict due to out of scope resource before authorization check
    assert_conflict
  end

  def test_team_member_can_view_resource_details
    sign_in_and_set_project(@team_member, @project)
    get :show, params: { tag_id: @tag.id }
    assert_response :success
  end

  # Version History Tests
  def test_team_member_can_view_a_past_version
    sign_in_and_set_project(@team_member, @project)
    version = create_version_for(@resource)
    get :show_version, params: { tag_id: @tag.id, version_id: version.id }
    assert_response :success
  end

  def test_user_cannot_view_a_past_version_without_project_role
    sign_in_and_set_project(@regular_user, @project)
    version = create_version_for(@resource)
    get :show_version, params: { tag_id: @tag.id, version_id: version.id }
    assert_conflict
  end

  # The latest version has nothing newer to reify, so snapshot_as_of
  # returns the live record itself - confirm the view renders as an
  # ordinary #show (no @historical_version), not as a read-only
  # historical snapshot of data that's actually current.
  def test_viewing_the_latest_version_renders_as_live_not_historical
    sign_in_and_set_project(@team_member, @project)
    version = create_version_for(@resource)
    get :show_version, params: { tag_id: @tag.id, version_id: version.id }
    assert_response :success
    assert_nil assigns(:historical_version)
  end

  # Restore Tests
  def test_accredited_user_can_restore_a_past_version
    sign_in_and_set_project(@accredited_user, @project)
    original_value = @resource.send(update_attribute_name)
    version = version_before_change(@resource) { @resource.update!(update_attribute_name => updated_attribute_value) }
    post :restore_version, params: { tag_id: @tag.id, version_id: version.id }
    assert_redirected_to tag_tagable_path(@tag)
    if original_value.nil?
      assert_nil @resource.reload.send(update_attribute_name)
    else
      assert_equal original_value, @resource.reload.send(update_attribute_name)
    end
  end

  def test_team_member_cannot_restore_a_past_version
    sign_in_and_set_project(@team_member, @project)
    version = version_before_change(@resource) { @resource.update!(update_attribute_name => updated_attribute_value) }
    post :restore_version, params: { tag_id: @tag.id, version_id: version.id }
    assert_forbidden
  end

  # New Action Tests
  def test_team_member_cannot_access_new_form
    sign_in_and_set_project(@team_member, @project)
    @unassigned_tag.update(tagable_type: tagable_type)
    get :new, params: { tag_id: @unassigned_tag.id }
    assert_response :forbidden
  end

  def test_accredited_user_can_access_new_form_for_existing_unassigned_tag
    sign_in_and_set_project(@accredited_user, @project)
    @unassigned_tag.update(tagable_type: tagable_type)
    get :new, params: { tag_id: @unassigned_tag.id }
    assert_response :success
  end

  def test_accredited_user_can_access_new_form_with_no_tag
    sign_in_and_set_project(@accredited_user, @project)
    get :new, params: { discipline_id: @discipline.id, tagable_type: tagable_type }
    assert_response :success
  end

  # Copy Tests - see TagablesController#copy_from_source_tagable, called
  # from #new's optional copy_from_tag_id param.
  # Checks update_attribute_name specifically (not every attribute) -
  # some models default other fields in their own setup_additional_form_data
  # hook (e.g. Cable#from_type/#to_type), which legitimately overrides a
  # blank copied value after the copy itself already ran correctly.
  def test_accredited_user_can_prefill_new_form_by_copying_a_resource_in_the_same_project
    sign_in_and_set_project(@accredited_user, @project)
    @resource.update!(update_attribute_name => updated_attribute_value)
    get :new, params: { discipline_id: @discipline.id, tagable_type: tagable_type, copy_from_tag_id: @tag.id }
    assert_response :success
    copied = assigns(resource_class.model_name.element)
    assert_equal updated_attribute_value, copied.public_send(update_attribute_name)
  end

  def test_accredited_user_cannot_copy_from_a_resource_in_another_project
    sign_in_and_set_project(@accredited_user, @project)
    get :new, params: { discipline_id: @discipline.id, tagable_type: tagable_type, copy_from_tag_id: @other_tag.id }
    assert_forbidden
  end

  def test_copy_from_tag_id_is_rejected_when_its_type_does_not_match_the_new_form
    sign_in_and_set_project(@accredited_user, @project)
    # update_columns bypasses Tag's own discipline/module validation - @wrong_tagable_type
    # is always an Electrical type (see setup_tagables_controller_test) and would fail
    # that validation outright for a non-Electrical discipline, same reason
    # test_cannot_create_for_tag_with_non_tagable_type uses update_columns too.
    @tag.update_columns(tagable_type: @wrong_tagable_type)
    get :new, params: { discipline_id: @discipline.id, tagable_type: tagable_type, copy_from_tag_id: @tag.id }
    assert_conflict
  end

  def test_team_member_cannot_access_new_form_even_with_a_valid_copy_from_tag_id
    sign_in_and_set_project(@team_member, @project)
    get :new, params: { discipline_id: @discipline.id, tagable_type: tagable_type, copy_from_tag_id: @tag.id }
    assert_response :forbidden
  end

  # Bulk Copy Tests - see TagablesController#copy/#create_copies.
  def test_copy_picker_lists_other_projects_but_not_the_current_one
    sign_in_and_set_project(@accredited_user_both_projects, @project)
    get :copy, params: { discipline_id: @discipline.id, tagable_type: tagable_type }
    assert_response :success
    assert_includes assigns(:source_projects), @other_project
    refute_includes assigns(:source_projects), @project
  end

  def test_copy_candidates_lists_tags_of_the_chosen_source_discipline
    sign_in_and_set_project(@accredited_user_both_projects, @project)
    get :copy, params: { discipline_id: @discipline.id, tagable_type: tagable_type,
      source_discipline_id: @other_discipline.id }
    assert_response :success
    assert_includes assigns(:candidates), @other_tag
  end

  def test_copy_candidates_is_forbidden_without_a_role_on_the_source_project
    sign_in_and_set_project(@accredited_user, @project)
    get :copy, params: { discipline_id: @discipline.id, tagable_type: tagable_type,
      source_discipline_id: @other_discipline.id }
    assert_forbidden
  end

  def test_accredited_user_can_bulk_copy_selected_resources_from_another_project
    sign_in_and_set_project(@accredited_user_both_projects, @project)
    # Bulk copy carries the source tag's own prefix/serial/suffix over
    # unchanged (see TagablesController#copy_selected_tagables) - give
    # @other_tag a prefix @discipline's own fixture tags don't already use
    # (they're all "AA", see the :unique_tag factory trait), so this test
    # exercises a clean copy rather than the tag-number-collision case.
    @other_tag.update_columns(prefix: "ZZ")
    assert_difference("#{resource_class}.count", 1) do
      post :create_copies, params: { discipline_id: @discipline.id, tagable_type: tagable_type,
        source_discipline_id: @other_discipline.id, tag_ids: [@other_tag.id] }
    end
    assert_redirected_to discipline_tagables_path(@discipline, tagable_type: tagable_type)
    # A fresh tag is created in @discipline - the source tag itself is untouched.
    @other_tag.reload
    assert_equal @other_discipline, @other_tag.discipline
  end

  # See ApplicationController#save_past_dud_keys - a DB-level unique
  # violation on one selected row shouldn't abort the whole batch, or
  # need retrying by hand, any more than #create's single-resource path
  # does (see the same-named test on CablesControllerTest, the one
  # tagable type that undefs this - Cable's own cross-discipline
  # cable_type validation fails before the save step this exercises).
  def test_bulk_copy_retries_past_a_dud_tagable_id_automatically
    sign_in_and_set_project(@accredited_user_both_projects, @project)
    @other_tag.update_columns(prefix: "ZZ")
    orphan_tagable_id = resource_class.maximum(:id).to_i + 1
    Tag.insert({ discipline_id: @discipline.id, prefix: "OR", serial: 9999, suffix: "",
      service: "orphan", stage: 1, tagable_type: tagable_type, tagable_id: orphan_tagable_id,
      created_at: Time.current, updated_at: Time.current })
    ActiveRecord::Base.connection.execute(
      "SELECT setval('#{resource_class.table_name}_id_seq', #{orphan_tagable_id - 1}, true)"
    )

    retry_limit = ApplicationController::RECORD_NOT_UNIQUE_RETRY_LIMIT
    expected_log = "Retrying save after a DB-level unique-constraint collision " \
      "(attempt 1/#{retry_limit}) - colliding key: (tagable_type, tagable_id) = (#{tagable_type}, #{orphan_tagable_id})"
    assert_logs(expected_log, :warn) do
      assert_difference("#{resource_class}.count", 1) do
        post :create_copies, params: { discipline_id: @discipline.id, tagable_type: tagable_type,
          source_discipline_id: @other_discipline.id, tag_ids: [@other_tag.id] }
      end
    end
    assert_redirected_to discipline_tagables_path(@discipline, tagable_type: tagable_type)
    created = resource_class.order(:id).last
    assert_not_equal orphan_tagable_id, created.id
  end

  def test_bulk_copy_reports_a_tag_number_collision_as_a_failure_rather_than_renaming_it
    sign_in_and_set_project(@accredited_user_both_projects, @project)
    # @other_tag keeps its fixture-default "AA" prefix/serial, which @tag
    # (in @discipline) already uses - same tag number in two disciplines
    # is exactly the collision #copy_selected_tagables leaves for
    # validation to catch, rather than silently renumbering it.
    assert_no_difference("#{resource_class}.count") do
      post :create_copies, params: { discipline_id: @discipline.id, tagable_type: tagable_type,
        source_discipline_id: @other_discipline.id, tag_ids: [@other_tag.id] }
    end
    assert_redirected_to discipline_tagables_path(@discipline, tagable_type: tagable_type)
    assert_match(/could not be copied/, flash[:alert])
  end

  def test_team_member_cannot_bulk_copy
    sign_in_and_set_project(@team_member, @project)
    assert_no_difference("#{resource_class}.count") do
      post :create_copies, params: { discipline_id: @discipline.id, tagable_type: tagable_type,
        source_discipline_id: @other_discipline.id, tag_ids: [@other_tag.id] }
    end
    assert_response :forbidden
  end

  def test_bulk_copy_is_forbidden_without_a_role_on_the_source_project
    sign_in_and_set_project(@accredited_user, @project)
    assert_no_difference("#{resource_class}.count") do
      post :create_copies, params: { discipline_id: @discipline.id, tagable_type: tagable_type,
        source_discipline_id: @other_discipline.id, tag_ids: [@other_tag.id] }
    end
    assert_forbidden
  end

  # Create Action Tests - Success Cases
  def test_accredited_user_can_create_with_existing_unassigned_tag
    sign_in_and_set_project(@accredited_user, @project)
    @unassigned_tag.update(tagable_type: tagable_type)
    assert_difference("#{resource_class}.count", 1) do
      post :create, params: params_with_existing_tag
    end

    @unassigned_tag.reload
    created_resource = @unassigned_tag.tagable
    # Core tagable invariant: the tag's type matches the class it actually holds.
    assert_equal resource_class.name, created_resource.class.name
    assert_equal created_resource.class.name, @unassigned_tag.tagable_type
    assert_redirected_to tag_tagable_path(@unassigned_tag)
    assert_successful_assignment_flash_message(created_resource)
  end

  def test_accredited_user_can_create_new_resource_and_tag
    sign_in_and_set_project(@accredited_user, @project)
    before_tag_count = Tag.count
    assert_difference("#{resource_class}.count", 1) do
      post :create, params: params_with_new_tag
    end
    assert_equal Tag.count, before_tag_count + 1
    # Find the created resource and tag
    created_tag = Tag.find_by(params_with_new_tag[resource_name][:tag].merge(tagable_type: tagable_type).except(:tagable_id))
    # Core tagable invariant: the tag's type matches the class it actually holds.
    assert_equal tagable_type, created_tag.tagable_type
    assert_equal created_tag.tagable_type, created_tag.tagable.class.name
    assert_redirected_to tag_tagable_path(created_tag)
    assert_successful_creation_flash_message(created_tag.tagable, created_tag)
  end

  # Create Action Tests - Failure Cases
  def test_team_member_cannot_create
    sign_in_and_set_project(@team_member, @project)
    @unassigned_tag.update(tagable_type: tagable_type)
    assert_no_difference("#{resource_class}.count") do
      post :create, params: params_with_existing_tag
    end
    assert_forbidden
  end

  def test_cannot_create_with_tag_that_is_not_in_the_database
    sign_in_and_set_project(@accredited_user, @project)
    assert_no_difference("#{resource_class}.count") do
      post :create, params: params_with_existing_tag.deep_merge(tag_id: 9999)
    end
    assert_conflict
  end

  def test_cannot_create_with_already_assigned_tag
    sign_in_and_set_project(@accredited_user, @project)
    assert_no_difference("#{resource_class}.count") do
      post :create, params: params_with_existing_tag.deep_merge(tag_id: @tag.id)
    end
    assert_conflict
  end

  # The universal controller derives the resource class from the tag's own
  # tagable_type, so "wrong controller for this tag" is no longer a scenario.
  # What still needs guarding is an unrecognised type reaching the controller,
  # and resource params nested under a key that disagrees with the resolved type.

  # Existing-tag path: a tag carrying a type that is not a tagable (stale data, or
  # an injected value) must be refused, not used to build a resource.
  def test_cannot_create_for_tag_with_non_tagable_type
    sign_in_and_set_project(@accredited_user, @project)
    @unassigned_tag.update_columns(tagable_type: "Project")
    assert_no_difference("#{resource_class}.count") do
      post :create, params: params_with_existing_tag
    end
    assert_conflict
  end

  # Discipline path: a tagable_type param that is not a tagable must be refused.
  def test_cannot_create_with_non_tagable_type_param
    sign_in_and_set_project(@accredited_user, @project)
    assert_no_difference("#{resource_class}.count") do
      post :create, params: params_with_new_tag.merge(tagable_type: "Project")
    end
    assert_conflict
  end

  # Resource params nested under a key for a different tagable type than the tag
  # signals a confused or injected request and is trapped as a conflict.
  def test_cannot_create_when_resource_params_key_mismatches_tag_type
    sign_in_and_set_project(@accredited_user, @project)
    @unassigned_tag.update(tagable_type: tagable_type)
    wrong_key = @wrong_tagable_type.constantize.model_name.param_key
    assert_no_difference("#{resource_class}.count") do
      post :create, params: { tag_id: @unassigned_tag.id, wrong_key => create_params }
    end
    assert_conflict
  end

  def test_cannot_create_with_existing_tag_and_invalid_param
    skip "Invalid param not defined" unless invalid_param.present?
    sign_in_and_set_project(@accredited_user, @project)
    assert_no_difference("#{resource_class}.count") do
      post :create, params: params_with_new_tag.deep_merge(resource_name => invalid_param)
    end

    if invalid_param.keys.any? { |key| 
          resource_class.defined_enums.key?(key.to_s) && 
          invalid_param[key].present? && 
          !resource_class.defined_enums[key.to_s].include?(invalid_param[key])
        }
      # Invalid enum values should raise conflict error
      assert_conflict
    else
      # Regular validation errors should render form with errors
      assert_response :unprocessable_content
      assert_template :new
      assert flash.now[:alert].present?
    end
  end

  def test_cannot_create_both_with_invalid_new_tag
    sign_in_and_set_project(@accredited_user, @project)
    assert_no_difference("#{resource_class}.count") do
      post :create, params: params_with_new_tag.deep_merge(resource_name => { tag: { stage: nil } })
    end
    assert_response :unprocessable_content
    assert_template :new
    assert flash.now[:alert].present?
  end

  def test_cannot_create_both_with_invalid_resource
    skip "Invalid param not defined" unless invalid_param.present?
    sign_in_and_set_project(@accredited_user, @project)
    assert_no_difference("#{resource_class}.count") do
      post :create, params: params_with_new_tag.deep_merge(resource_name => invalid_param)
    end
    if invalid_param.keys.any? { |key| 
          resource_class.defined_enums.key?(key.to_s) && 
          invalid_param[key].present? && 
          !resource_class.defined_enums[key.to_s].include?(invalid_param[key])
        }
      # Invalid enum values should return conflict response
      assert_conflict
    else
      # Regular validation errors should render form with errors
      assert_response :unprocessable_content
      assert_template :new
      assert flash.now[:alert].present?
    end
  end

  # Edit Action Tests
  def test_team_member_cannot_access_edit_form
    sign_in_and_set_project(@team_member, @project)
    get :edit, params: { tag_id: @tag.id }
    assert_forbidden
  end

  def test_accredited_user_can_access_edit_form
    sign_in_and_set_project(@accredited_user, @project)
    get :edit, params: { tag_id: @tag.id }
    assert_response :success
  end

  # Update Action Tests - Success case
  def test_accredited_user_can_update
    sign_in_and_set_project(@accredited_user, @project)
    patch :update, params: 
      { tag_id: @tag.id, resource_name => { update_attribute_name => updated_attribute_value } }
    assert_equal updated_attribute_value, @resource.reload.send(update_attribute_name)
    assert_redirected_to tag_tagable_path(@tag)
    assert_successful_update_flash_message
  end

  # Update Action Tests - Failure cases
  def test_team_member_cannot_update
    sign_in_and_set_project(@team_member, @project)
    original_value = @resource.send(update_attribute_name)
    patch :update, params: 
      { tag_id: @tag.id, resource_name => { update_attribute_name => updated_attribute_value } }
    assert_forbidden
    assert_equal original_value, @resource.reload.send(update_attribute_name)
  end

  def test_accredited_user_cannot_update_with_invalid_param
    skip "Invalid param not defined" unless invalid_param.present?
    sign_in_and_set_project(@accredited_user, @project)
    original_value = @resource.send(update_attribute_name)
    patch :update, params: 
      { tag_id: @tag.id, resource_name => { update_attribute_name => updated_attribute_value }.merge(invalid_param) }

    if invalid_param.keys.any? { |key|
          resource_class.defined_enums.key?(key.to_s) &&
          invalid_param[key].present? &&
          !resource_class.defined_enums[key.to_s].include?(invalid_param[key])
        }
      # Invalid enum values should return conflict response
      assert_conflict
    else
      # Regular validation errors should render form with errors
      assert_response :unprocessable_content
      assert_template :edit
      assert flash.now[:alert].present?
    end
    assert_equal original_value, @resource.reload.send(update_attribute_name)
  end

  # Destroy Action Tests
  def test_accredited_user_cannot_destroy
    sign_in_and_set_project(@accredited_user, @project)
    assert_no_difference("#{resource_class}.count") do
      delete :destroy, params: { tag_id: @tag.id }
    end
    assert_forbidden
  end

  def test_admin_can_destroy
    sign_in_and_set_project(@admin, @project)
    assert_difference("#{resource_class}.count", -1) do
      delete :destroy, params: { tag_id: @tag.id }
    end
    assert_redirected_to discipline_tagables_path(@discipline, tagable_type: tagable_type)
    assert_successful_destroy_flash_message
  end

  private

    # Helper methods

    def searchable_enums
      resource_class.defined_enums.keys & resource_class.ransackable_attributes
    end

    # See ControllerTestHelper's identical helpers for why: save_with_version
    # forces a version with nothing dirty (needed since not every model has
    # a convenient column to touch), and the forced baseline plus the
    # block's own real change must share one with_versioning call, since
    # PaperTrail is disabled by default in test env.
    def create_version_for(record)
      with_versioning { record.paper_trail.save_with_version }
      record.versions.last
    end

    def version_before_change(record)
      version = nil
      with_versioning do
        record.paper_trail.save_with_version
        version = record.versions.last
        yield
      end
      version
    end

    def resource_class
      self.class.name.sub('ControllerTest', '').singularize.constantize
    end

    # Overridable - a bare (core-shared) tagable type, e.g. Cable, has no
    # module of its own to derive a discipline name from.
    def discipline_name_for_tagable_tests
      resource_class.module_parent_name
    end

    def resource_name
      # Convert class name to underscored symbol
      # e.g., "Electrical::Heater" -> :electrical_heater
      resource_class.model_name.param_key.to_sym
    end

    def new_tag_params
      { tag: { discipline_id: @discipline.id, 
        prefix: 'TEST',
        serial: 123,
        suffix: '', 
        service: 'TEST', 
        stage: 1,
        notes: 'TEST',
        tagable_id: nil, 
        tagable_type: nil } }
    end

    # These methods may be overridden by the including test class
    def params_with_existing_tag
      { tag_id: @unassigned_tag.id, resource_name => create_params }
    end

    # [TODO] - a more reliable way of generating a unique serial number would be a good idea.
    def params_with_new_tag
      { discipline_id: @discipline.id, tagable_type: tagable_type, resource_name => create_params.merge(new_tag_params) }
    end

    def create_params
      raise NotImplementedError, "Including class must implement create_params"
    end

    def invalid_param
      raise NotImplementedError, "Including class must implement invalid_param"
    end

    def updated_attribute_value(original_value)
      raise NotImplementedError, "Including class must implement updated_attribute_value"
    end

    def update_param
      raise NotImplementedError, "Including class must implement update_param"
    end

    def setup_model_specific_data
      # Override in including class for model-specific setup (e.g., cable_types)
    end

    # Flash message helpers
    def assert_successful_assignment_flash_message(resource)
      expected = I18n.t('flash.tagables.assigned_to',
        tag: @unassigned_tag.full_tag,
        resource_name: I18n.t("activerecord.models.#{resource_class.model_name.i18n_key}.one"),
        id: resource.id)
      assert_flash_message :success, expected
    end

    def assert_successful_creation_flash_message(resource, tag)
      expected = I18n.t('flash.tagables.created_and_assigned',
        tag: tag.full_tag,
        resource_name: I18n.t("activerecord.models.#{resource_class.model_name.i18n_key}.one"),
        id: resource.id)
      assert_flash_message :success, expected
    end

    def assert_successful_update_flash_message
      expected = I18n.t('flash.update.notice',
        resource_name: I18n.t("activerecord.models.#{resource_class.model_name.i18n_key}.one"))
      assert_flash_message :success, expected
    end

    def assert_successful_destroy_flash_message
      expected = I18n.t('flash.destroy.notice',
        resource_name: I18n.t("activerecord.models.#{resource_class.model_name.i18n_key}.one"))
      assert_flash_message :success, expected
    end
end
