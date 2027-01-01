# frozen_string_literal: true
require "helpers/system_test_helpers"
require "application_system_test_case"

class ProjectsSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers
  include Warden::Test::Helpers
  include SystemTestHelpers
  
  setup do
    setup_projects_and_users
    setup_disciplines(name: 'Electrical')
    setup_accredited_users(:designer)
    setup_tags
    setup_model_specific_data
  end

  def setup_model_specific_data
    @resource = @project

    # Fields that should appear in index, with sort links and values.
    @index_fields = %i[code title description frequency]

    # Index fields with ransack search capability.
    @search_fields = %i[code title description frequency]

    # Attribute fields that should appear in show.
    @show_fields = %i[description frequency]

    # Fields that should appear in forms. nil uses the @resource value.
    @new_fields = { code: "TT", title: "New Project", description: "This is a test project", frequency: "hz60" }
    # code is read-only once created - shown disabled on the edit form
    @edit_fields = @new_fields.except(:code)
  end

  # Swatch and discipline inputs are filled in by the create test itself.
  def fill_in_model_specific_fields; end

  test "unauthenticated users should not see projects link" do
    visit root_url
    refute_selector "a[href='projects_url']"
  end

  test "team member with only one project will have current_project automatically set" do
    skip "This does not appear to be working in test. It works in development." # This does not appear to be working in test. It works in development.
    sign_in @team_member
    # Click the project dropdown toggle
  end

  test "setting the current project" do
    sign_in @project_manager
    visit root_url
    find("#project-menu-btn").click
    within ".dropdown-menu" do
      assert_selector "a", text: I18n.t('actions.select')
      click_on I18n.t('actions.select')  # Click on the project select link
    end
    assert_current_path select_projects_path
    assert_text I18n.t("projects.select.header")
    assert page.title.include?(I18n.t("projects.select.title"))

    select_via_tom_select("project_id", with: @project.long_label)
    click_on I18n.t('actions.set') # Set the current project
    # Returns to back or root...
    assert_selector "#project-menu-btn", text: @project.code # Indicates that the current project is set
  end

  test "user without projects sees a message instead of the picker" do
    sign_in create(:user)
    visit select_projects_path
    assert_text I18n.t("projects.select.header")
    assert_link I18n.t("menu.contact"), href: site_contact_path
    refute_selector "#project_id"
    refute_button I18n.t('actions.set')
    assert_link I18n.t("projects.select.cancel")
  end

  test "team member view the projects index" do
    sign_in @team_member
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit root_url
    
    # Click the dropdown toggle
    find("#project-menu-btn").click
    
    # Now the dropdown should be visible
    # You can then interact with dropdown items
    within ".dropdown-menu" do
      assert_selector "a", text: I18n.t('activerecord.models.project', count: 0)
      click_on I18n.t('activerecord.models.project', count: 0)  # Click on the projects index link
    end
    assert_current_path projects_path
    assert_text I18n.t("projects.index.header")
    assert page.title.include?(I18n.t("projects.index.title"))

    refute_selector "a[href='#{new_project_path}']" # team member cannot create new project

    index_field_assertions
    assert_selector "a[href*='q%5Bs%5D=description']"

    assert_nav_button(:show, @project, icon_only: true)
    refute_selector "a[href='#{edit_project_path(@project)}']"  # team member cannot edit project
    refute_delete(project_path(@project)) # team member cannot delete project
  end

  test "project manager view the projects index" do
    sign_in @project_manager
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit root_url
    
    # Click the dropdown toggle
    find("#project-menu-btn").click
    
    # Now the dropdown should be visible
    # You can then interact with dropdown items
    within ".dropdown-menu" do
      assert_selector "a", text: I18n.t('activerecord.models.project.other')
      click_on I18n.t('activerecord.models.project.other')  # Click on the project link
    end
    assert_current_path projects_path # project manager has 2 projects

    # only admin can create new project
    refute_selector "a[href='#{new_project_path}']" # project manager cannot create new project

    # search and header fields
    assert_selector "input.search_field"
    %i[code title description frequency].each do |field|
      assert_selector "a.sort_link", text: Project.human_attribute_name(field)
    end
    assert_nav_button(:show, @project)
    refute_selector "a[href='#{project_path(@other_project)}']" # Only shows projects where user has a role
    assert_nav_button(:edit, @project, path: edit_project_path(@project))
    refute_delete(project_path(@project))  # project manager cannot delete project
  end

  test "admin view the projects index" do
    sign_in @admin
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit projects_path
    assert_current_path projects_path

    assert_nav_button(:new, path: new_project_path) # admin can create new project

    assert_nav_button(:show, @project, icon_only: true)# Admin can see all projects
    assert_nav_button(:edit, @project, path: edit_project_path(@project), icon_only: true)# Admin can edit all projects
    refute_delete(project_path(@project)) # only app owner can delete projects
  end

  test "app_owner viewing the projects index" do
    sign_in @app_owner
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit projects_path
    assert_current_path projects_path

    assert_nav_button(:new, path: new_project_path) # app_owner can create new project

    assert_nav_button(:show, @project, icon_only: true)# app_owner can see all projects
    assert_nav_button(:edit, @project, path: edit_project_path(@project), icon_only: true)# app_owner can edit all projects
    assert_nav_button(:delete, @project, icon_only: true) # app_owner can delete projects
  end

  test "team member show project" do
    sign_in @team_member
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit root_url
    
    # Click the dropdown toggle
    find("#project-menu-btn").click
    
    # Now the dropdown should be visible
    # You can then interact with dropdown items
    within ".dropdown-menu" do
      assert_selector "a[href='#{project_path(@project)}']", 
        text: [I18n.t('actions.show'), @project.code].join(" ")
      click_on [I18n.t('actions.show'), @project.code].join(" ") # Click on the project link
    end
    assert_current_path project_path(@project)

    assert_text I18n.t("projects.show.header", label: @project.code)
    assert page.title.include?(I18n.t("projects.show.title"))

    # Header bar navigation links
    assert_nav_button(:index, path: projects_path) # Link back to projects index
    assert_nav_button_disabled(:previous)
    assert_nav_button_disabled(:next)
    refute_selector "a[href='#{edit_project_path(@project)}']" # Link to edit project
    refute_selector "a[href='#{project_path(@project)}'][data-turbo-method='delete']" # delete icon

    @show_fields.each { |field| assert_text Project.human_attribute_name(field) }
    field_display_assertions(@show_fields)

    # Project scoped tag and document links
    assert_selector "a[href='#{project_tags_path(@project)}']"
    assert_selector "a[href='#{project_documents_path(@project)}']"
    refute_selector "a[href='#{project_doc_types_path(@project)}']"
    assert_selector "a[href='#{project_locations_path(@project)}']" # Any project role can see locations

    # Discipline links 
    assert_selector "h5", text: I18n.t('disciplines.index.header', scope_text: @project.label)
    @project.disciplines.each do |discipline|
      text = "#{discipline.code}: #{discipline.display_name}"
      assert_selector "a[href='#{discipline_path(discipline)}']", text: text
      # assert_selector "a[href='#{discipline_path(discipline)}'], [aria-label=I18n.t('actions.show')]"
      assert_selector "a[href='#{discipline_documents_path(discipline)}']"
    end

    # Users section
    assert_selector "h5", text: I18n.t('users.users.header', scope_text: @project.long_label)
    %i[project_manager project_admin team_member].each do |user_role|
      user = instance_variable_get("@#{user_role}")
      assert_text user.name
      assert_text user.email
      assert_text I18n.t("rolify.names.#{user_role}")
      assert_nav_button(:show, user)
    end
    
    refute_text @app_owner.name
    refute_text @app_owner.email
    refute_text I18n.t("rolify.names.app_owner")
    refute_selector "a[href='#{user_path(@app_owner)}']", text: I18n.t('actions.show')
    refute_selector "a[href='#{user_path(@regular_user)}']", text: I18n.t('actions.show')
  end

  test "document controller show project" do
    @team_member.grant(:data_controller, @project)
    sign_in @team_member
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit project_path(@project)
    assert_current_path project_path(@project)

    assert_nav_button(:index, path: projects_path) # Link back to projects index

    refute_selector "a[href='#{edit_project_path(@project)}']" # Link to edit project
    refute_delete(project_path(@project))

    # Swatch drop down

    # Project scoped tag and document links 
    assert_selector "a[href='#{project_tags_path(@project)}']"
    assert_selector "a[href='#{project_documents_path(@project)}']"
    assert_selector "a[href='#{project_doc_types_path(@project)}']"
  end

  test "project manager show project" do
    sign_in @project_manager
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit project_path(@project)
    assert_current_path project_path(@project)

    assert_nav_button(:index, path: projects_path) # Link back to projects index
    assert_nav_button(:edit, @project, path: edit_project_path(@project)) # Project manager can edit project
    refute_delete(project_path(@project)) # Project manager cannot delete project
  end

  test "app owner show project" do
    sign_in @app_owner
    visit project_path(@project)
    assert_current_path project_path(@project)

    assert_nav_button(:index, path: projects_path) # Link back to projects index
    assert_nav_button(:edit, @project, path: edit_project_path(@project)) # App owner can edit project
    assert_nav_button(:delete, @project, path: project_path(@project)) # App owner can delete project
  end

  test "app_owner create new project" do
    sign_in @app_owner
    visit projects_path
    click_link(href: new_project_path)
    assert_current_path new_project_path
    assert_text I18n.t("projects.new.header")
    assert page.title.include?(I18n.t("projects.new.title"))

    field_form_new_assertions(@new_fields)
    assert_selector "select[name='project[swatch_id]']"
    assert_selector "button[type='submit']"
    assert_selector "a.btn.btn-warning", text: I18n.t('actions.discard')

    # Discipline checklist - each option shows its code and is annotated
    # with whether it's backed by a real module yet.
    Discipline.standard_options.each do |code, attrs|
      checkbox_text = find("label[for='discipline_code_#{code}']").text
      assert_includes checkbox_text, code.to_s
      assert_includes checkbox_text, attrs[:module].present? ? I18n.t('projects.form.module_ready') : I18n.t('projects.form.module_pending')
    end

    # Presentation settings have no option preselected on a new project
    %w[tag_prefix_separator tag_suffix_separator tag_serial_digits].each do |setting|
      assert_selector "input[type='radio'][name='project[#{setting}]']", minimum: 2
      assert_no_selector "input[type='radio'][name='project[#{setting}]']:checked"
    end

    # Complete the form
    fill_in_resource_fields
    fill_in "project[label_separator]", with: ": "
    find("input[type='radio'][name='project[tag_prefix_separator]'][value='-']").click
    find("input[type='radio'][name='project[tag_suffix_separator]'][value='']").click
    find("input[type='radio'][name='project[tag_serial_digits]'][value='5']").click
    select "app_theme", from: "project_swatch_id"
    check "discipline_code_E"
    check "discipline_code_J"

    # Save the new project
    click_button I18n.t('actions.create')
    sleep 0.1  # Give database time to commit
    new_project = Project.find_by(code: "TT")
    assert_current_path project_path(new_project)
    assert_text "New Project"
    assert_text I18n.t("flash.create.notice", resource_name: I18n.t("activerecord.models.project", count: 1))
    assert_equal %w[E J], new_project.disciplines.order(:code).pluck(:code)
    assert_equal "hz60", new_project.frequency
    assert_equal [": ", "-", "", 5],
      new_project.slice(:label_separator, :tag_prefix_separator, :tag_suffix_separator, :tag_serial_digits).values
    # The show page quotes separators. Capybara reads the non-breaking space
    # that keeps a separator's spaces visible as a plain space.
    assert_text "\": \""
    assert_text "\"-\""
  end

  test "project manager edit project" do
    sign_in @project_manager
    visit projects_path
    click_link(href: edit_project_path(@project))
    assert_current_path edit_project_path(@project)
    assert_text I18n.t("projects.edit.header", label: @project.label)
    assert page.title.include?(I18n.t("projects.edit.title"))

    field_form_edit_assertions(@edit_fields)
    assert_selector "button[type='submit']"
    assert_selector "a.btn.btn-warning", text: I18n.t('actions.discard')

    # Complete the form
    fill_in "project_title", with: "Modified Test Project"
    fill_in "project_description", with: "This is a modified test project"
    click_button I18n.t('actions.update')

    assert_current_path project_path(@project)
    assert_text "Modified Test Project"

    # Make another edit to test the show view link, and then discard
    click_link(href: edit_project_path(@project))
    assert_current_path edit_project_path(@project)
    fill_in "project_title", with: "Reverted Test Project"
    accept_confirm do
      click_link(text: I18n.t('actions.discard'))
    end
    assert_current_path project_path(@project)
    assert_text "Modified Test Project"
    
  end

  test "app owner destroy project from the index view" do
    sign_in @app_owner
    visit projects_path
     # Find the actual delete link and inspect its href
    click_delete(project_path(@project))
    assert_current_path projects_path
    refute_selector "a[href='#{project_path(@project)}']"
    assert_text I18n.t("flash.destroy.notice", resource_name: I18n.t("activerecord.models.project", count: 1))
  end

  test "app owner destroy project from the show view" do
    sign_in @app_owner
    visit project_path(@project)
     # Find the actual delete link and inspect its href
    click_delete(project_path(@project))
    assert_current_path projects_path
    refute_selector "a[href='#{project_path(@project)}']"
    assert_text I18n.t("flash.destroy.notice", resource_name: I18n.t("activerecord.models.project", count: 1))
  end

end
