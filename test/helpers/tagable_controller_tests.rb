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
