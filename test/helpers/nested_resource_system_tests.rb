# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
require "helpers/system_test_helpers"

# Generic CRUD system test flow for a resource nested one level under a
# single parent - project, discipline, tag, document, or any future nesting
# option the scaffold generator adds. The including class only needs to
# define resource_index_path and new_resource_path (the two routes that
# actually vary by nesting type) and set up the usual @resource/@resource2/
# @admin/@team_member/@accredited_user/@resource_index_header/
# @resource_index_title ivars - everything from there (content check, show,
# new, edit, update, delete, next/previous) follows by convention.
module NestedResourceSystemTests
  extend ActiveSupport::Concern
  include TestSetupHelpers
  include SystemTestHelpers

  def setup_common_data
    setup_projects_and_users
  end

  def test_setup_is_valid
    assert @project.valid?
    assert @project.persisted?
    assert @admin.valid?
    assert @admin.persisted?
    assert @team_member.valid?
    assert @team_member.persisted?
    assert @regular_user.valid?
    assert @regular_user.persisted?
    assert @accredited_user.valid?
    assert @accredited_user.persisted?
    assert @resource.valid?
    assert @resource.persisted?
    assert @resource2.valid?
    assert @resource2.persisted?
  end

  def test_team_member_view_index
    sign_in @team_member
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit resource_index_path
    assert_current_path resource_index_path

    resource_index_assertions
    # Variable assertions
    refute_selector "a[href='#{new_resource_path}']" # team member cannot create resource
    refute_selector "a[href='#{edit_resource_path(@resource)}']" # team member cannot edit resource
    refute_delete(resource_path(@resource)) # team member cannot delete resource
  end

  def test_accredited_user_view_index
    sign_in @accredited_user
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit resource_index_path
    assert_current_path resource_index_path

    resource_index_assertions
    assert_nav_button(:new, path: new_resource_path) # Link to new resource
    assert_nav_button(:edit, @resource, path: edit_resource_path(@resource)) # accredited user can edit resource
    refute_delete(resource_path(@resource)) # accredited user cannot delete resource
  end

  def test_admin_view_index
    sign_in @admin
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit resource_index_path
    assert_current_path resource_index_path

    resource_index_assertions
    assert_nav_button(:new, path: new_resource_path) # Link to new resource
    assert_nav_button(:edit, @resource, path: edit_resource_path(@resource)) # admin can edit resource
    assert_nav_button(:delete, @resource, icon_only: true) # admin can delete resource
  end

  def test_team_member_navigating_to_resource_show_view
    sign_in @team_member
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit resource_index_path
    assert_current_path resource_index_path

    click_link href: resource_path(@resource)
    assert_current_path resource_path(@resource)

    show_assertions
    # Variable assertions
    refute_selector "a[href='#{edit_resource_path(@resource)}']"
    refute_delete(resource_path(@resource)) # team member cannot delete resource
    refute_selector "a[href='#{new_resource_path}']"
  end

  def test_team_member_test_next_and_previous_buttons
    sign_in @team_member
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit resource_path(@resource)
    assert_current_path resource_path(@resource)

    # Header bar should include disabled previous button and enabled next button
    assert_nav_button_disabled(:previous)
    assert_nav_button(:next, @resource2)

    click_link I18n.t('actions.next')
    assert_current_path resource_path(@resource2)

    # Header bar should include enabled previous button and disabled next button
    assert_nav_button(:previous, @resource)
    assert_nav_button_disabled(:next)

    click_link I18n.t('actions.previous')
    assert_current_path resource_path(@resource)
  end

  def test_accredited_user_resource_show_view
    sign_in @accredited_user
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit resource_path(@resource)
    assert_current_path resource_path(@resource)

    show_assertions
    # Variable assertions
    assert_nav_button(:edit, @resource, path: edit_resource_path(@resource))
    refute_delete(resource_path(@resource))
    assert_nav_button(:new, path: new_resource_path)
  end

  def test_admin_resource_show_view
    sign_in @admin
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit resource_path(@resource)
    assert_current_path resource_path(@resource)

    show_assertions
    # Variable assertions
    assert_nav_button(:edit, @resource, path: edit_resource_path(@resource))
    assert_nav_button(:delete, @resource)
    assert_nav_button(:new, path: new_resource_path)
  end

  def test_accredited_user_navigating_to_resource_new_view_from_show
    sign_in @accredited_user
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit resource_path(@resource)
    assert_current_path resource_path(@resource)

    find("a[href='#{new_resource_path}']").click
    assert_current_path new_resource_path

    new_resource_form_assertions
  end

  def test_admin_navigating_to_resource_new_view_from_index
    sign_in @admin
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit resource_index_path
    assert_current_path resource_index_path

    find("a[href='#{new_resource_path}']").click
    assert_current_path new_resource_path
  end

  def test_accredited_user_create_resource
    # TODO: This test will fail on any uniqueness requirements - it duplicates the factory
    # Make a routine to make any field unique if needed
    sign_in @accredited_user
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit resource_index_path
    assert_current_path resource_index_path

    find("a[href='#{new_resource_path}']").click
    assert_current_path new_resource_path

    new_resource_form_assertions
    fill_in_resource_fields
    assert_difference -> { resource_class.count }, 1 do
      # Submit the form data
      click_button create_button_label
      sleep 1.0  # Give database time to commit
    end
    # [TODO: find a way to make this safe by getting the correct record just saved]
    new_resource = resource_class.last
    assert_current_path resource_path(new_resource)
  end

  def test_accredited_team_member_edit_resource
    sign_in @accredited_user
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit resource_index_path
    assert_current_path resource_index_path
    original = @resource

    find("a[href='#{edit_resource_path(@resource)}']").click
    assert_current_path edit_resource_path(@resource)
    assert_text I18n.t("#{view_key}.edit.header", label: @resource.long_label)
    assert page.title.include?(I18n.t("#{view_key}.edit.title"))

    edit_resource_form_assertions

    @edit_attributes.each do |field, value|
      fill_in "#{resource_class.model_name.param_key}[#{field}]", with: value
    end

    # Submit the form data
    click_button I18n.t('actions.update')
    sleep 1.0  # Give database time to commit
    @resource.reload
    assert_current_path resource_path(@resource)
    @edit_attributes.each do |field, value|
      assert_text value
      assert @resource.send(field) == value
    end
    assert_text I18n.t("flash.update.notice",
      resource_name: I18n.t("activerecord.models.#{resource_class.model_name.i18n_key}.one"))

    # Edit again to test the show view link
    find("a[href='#{edit_resource_path(@resource)}']").click
    assert_current_path edit_resource_path(@resource)

    @edit_attributes.each do |key, value|
      fill_in "#{resource_class.model_name.param_key}[#{key}]", with: original.send(key)
    end

    accept_confirm do
      click_link(text: I18n.t('actions.discard'))
    end
    assert_current_path resource_path(@resource)
    @edit_attributes.each do |key, value|
      assert_text value
      assert_equal value, @resource.send(key)
    end
  end

  def test_admin_destroy_resource_from_the_index_view
    sign_in @admin
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit resource_index_path
    assert_current_path resource_index_path

    click_delete(resource_path(@resource))
    assert_current_path resource_index_path
    refute_selector "a[href='#{resource_path(@resource)}']"
    assert_text I18n.t("flash.destroy.notice",
      resource_name: I18n.t("activerecord.models.#{resource_class.model_name.i18n_key}.one"))
  end

  def test_admin_destroy_resource_from_the_show_view
    sign_in @admin
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit resource_path(@resource)
    assert_current_path resource_path(@resource)

    click_delete(resource_path(@resource))
    assert_current_path resource_index_path
    refute_selector "a[href='#{resource_path(@resource)}']"
    assert_text I18n.t("flash.destroy.notice", resource_name: @resource.model_name.human)
  end

  private # Helper methods

    # The new form's submit button text - "Create" for most resources,
    # but overridden by including classes whose new form reads
    # differently (e.g. change_management's "Submit").
    def create_button_label
      I18n.t('actions.create')
    end

    # Generalised for any single-parent nesting type - the including class
    # provides resource_index_path/new_resource_path (the only routes that
    # vary by nesting type) plus these header/title ivars.
    def resource_index_assertions
      assert_text @resource_index_header
      assert page.title.include?(@resource_index_title)

      assert_nav_button(:show, @resource, icon_only: true) # Link to resource show view
      index_field_assertions
    end
end
