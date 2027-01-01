# frozen_string_literal: true
require "helpers/test_setup_helpers"
require "application_system_test_case"
require "helpers/system_test_helpers"
class TagsSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers
  include Warden::Test::Helpers
  include SystemTestHelpers

  setup do
    setup_common_data
    setup_accredited_users(:designer)
    setup_tags
    setup_model_specific_data
  end

  def setup_model_specific_data
    @resource = @tag
    @discipline_resource_index_header = I18n.t('tags.index.header', 
      scope_text: [@discipline.project.code, I18n.t("activerecord.models.discipline.one"), @discipline.long_label].join(' '))
    @project_resource_index_header = I18n.t('tags.index.header', 
      scope_text: [I18n.t("activerecord.models.project.one"), @project.label].join(': '))
    @project_resource_index_title = @discipline_resource_index_title = I18n.t('tags.index.title')
    # List fields that should appear in index. 
    # The generator will include test for sort link header for each column, 
    # and try to find an appropriate value field for the type.
    @index_fields = %i[stage full_tag service parent notes]

    # List index fields that should have ransack search capability.
    # The generator will only test for "contains" fields (_cont).
    # Don't include numeric or date fields, add model specific tests for these later in this file.
    @search_fields = %i[prefix serial service notes]

    # List all fields that should appear in show (usually all)
    @show_fields = %i[stage notes]
    @show_associations = %i[parent tagable project discipline location]

    # List all fields that should appear in forms (usually all).
    # New and edit required separately because some models have read only fields that can't be edited.
    # Set a valid value for each field if required to be unique, set nil for factory default.
    # Document model has its own way to ensure uniqueness by setting serial internally.
    @new_fields = { stage: nil, notes: nil, parent: nil, location: nil }
    @edit_fields = @new_fields

    @model_special_cases = { parent: nil, tagable: nil }
    # Set an attribute/s to be modified in edit test
    # Only working with text fields at present
    @edit_attributes = { service: "REVISED FOR TEST" }
  end

  test "team member viewing the project tags index" do
    sign_in_and_set_project @team_member, @project
    # Mock current_project and pundit_user for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    # ApplicationController.any_instance.stubs(:pundit_user).returns(ApplicationPolicy::UserContext.new(@team_member, @project))
    visit root_url
    find("#project-menu-btn").click
    # Click the project show link
    within "[aria-labelledby='project-menu-btn']" do
      assert_selector "a", text: [I18n.t('actions.show'), @project.code].join(" ")
      click_on [I18n.t('actions.show'), @project.code].join(" ")
    end
    assert_current_path project_path(@project)

    # Click the project tags link
    click_link(href: project_tags_path(@project))
    assert_current_path project_tags_path(@project)

    assert_text I18n.t("tags.index.header", 
      scope_text: [I18n.t("activerecord.models.project.one"), @project.label].join(' '))
    assert page.title.include?(I18n.t("tags.index.title"))

    # Links
    assert_nav_button(:show_project, @project) # Link back to show project
    # Cannot create tag from project view - need discipline
    refute_link I18n.t('actions.new'), href: new_discipline_tag_path(@discipline) 
    assert_nav_button(:show, @tag, icon_only: true)
    # Variable link assertions
    refute_link I18n.t('actions.edit'), href: edit_tag_path(@tag) # team member cannot edit tag
    refute_delete(tag_path(@tag)) # team member cannot delete tag

    # index search fields, headers, fields
    index_field_assertions
  end

  test "team member viewing the discipline tags index" do
    sign_in_and_set_project @team_member, @project
    # Mock current_project and pundit_user for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    # ApplicationController.any_instance.stubs(:pundit_user).returns(ApplicationPolicy::UserContext.new(@team_member, @project))
    visit root_url
    find("#project-menu-btn").click
    # Click the project show link
    within "[aria-labelledby='project-menu-btn']" do
      assert_selector "a", text: [I18n.t('actions.show'), @project.code].join(" ")
      click_on [I18n.t('actions.show'), @project.code].join(" ")
    end
    assert_current_path project_path(@project)
    # Click the discipline tags link
    click_link(href: discipline_tags_path(@discipline))
    assert_current_path discipline_tags_path(@discipline)
    assert_text I18n.t("tags.index.header", 
      scope_text: [@project.code, I18n.t("activerecord.models.discipline.one"), @discipline.long_label].join(' '))
    assert page.title.include?(I18n.t("tags.index.title"))

    # Links
    assert_nav_button(:show_project, @project) # Link back to show project
    assert_nav_button(:show_discipline, @discipline) # Link back to show discipline
    # Team member cannot create new tags
    refute_link I18n.t('actions.new'), href: new_discipline_tag_path(@discipline) 
    assert_nav_button(:show, @tag, icon_only: true)
    # Variable link assertions
    refute_link I18n.t('actions.edit'), href: edit_tag_path(@tag) # team member cannot edit tag
    refute_delete(tag_path(@tag)) # team member cannot delete tag

    # index search fields
    index_field_assertions
  end

  test "accredited user viewing the project tags index" do
    sign_in @accredited_user
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit project_tags_path(@project)

    # Cannot create new tag without discipline
    refute_link I18n.t('actions.new'), href: new_discipline_tag_path(@discipline) 

    # Links
    assert_nav_button(:show, @tag, icon_only: true)
    assert_nav_button(:edit, @tag, path: edit_tag_path(@tag), icon_only: true) # accredited user can edit tag
    refute_delete(tag_path(@tag)) # accredited user cannot delete tag
  end

  test "accredited user viewing the discipline tags index" do
    sign_in @accredited_user
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit discipline_tags_path(@discipline)
    assert_current_path discipline_tags_path(@discipline)

    # Accredited user can link to new tag
    assert_nav_button(:new, path: new_discipline_tag_path(@discipline))

    # Links
    assert_nav_button(:show, @tag, icon_only: true)
    assert_nav_button(:edit, @tag, path: edit_tag_path(@tag), icon_only: true)
    refute_delete(tag_path(@tag)) # accredited user cannot delete tag
  end

  test "admin viewing the project tags index" do
    sign_in @admin
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit project_tags_path(@project)

    # Links
    assert_nav_button(:show, @tag, icon_only: true)
    assert_nav_button(:edit, @tag, path: edit_tag_path(@tag), icon_only: true) # admin can edit tag
    assert_nav_button(:delete, @tag, icon_only: true) # admin can delete 
  end

  test "admin user viewing the discipline tags index" do
    sign_in @project_admin
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit discipline_tags_path(@discipline)
    assert_current_path discipline_tags_path(@discipline)

    # Admin can link to new tag
    assert_nav_button(:new, path: new_discipline_tag_path(@discipline))

    # Links
    assert_nav_button(:show, @tag, icon_only: true)
    assert_nav_button(:edit, @tag, path: edit_tag_path(@tag), icon_only: true) # admin can edit tag
    assert_nav_button(:delete, @tag, icon_only: true) # admin can delete 
  end

  test "team member viewing the tag show view" do
    sign_in @team_member
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit discipline_tags_path(@discipline)
    assert_current_path discipline_tags_path(@discipline)
    click_link(href: tag_path(@tag))
    assert_current_path tag_path(@tag)
    assert_text I18n.t("tags.show.header", label: @tag.long_label)
    assert page.title.include?(I18n.t("tags.show.title"))

    # Header bar navigation links
    assert_nav_button(:index_project, path: project_tags_path(@project), label: @project.code) # Link back to project tags index
    assert_nav_button(:index_discipline, path: discipline_tags_path(@discipline), label: [@discipline.label, I18n.t("actions.index")].join(" ")) # Link back to discipline tags index - current label uses discipline.label (code), not name; see DEVELOPER_NOTES on labels/long_labels
    refute_link I18n.t('actions.edit'), href: edit_tag_path(@tag) # team member cannot edit tag
    refute_delete(tag_path(@tag))  # team member cannot delete tag
    refute_link I18n.t('actions.new'), href: new_discipline_tag_path(@discipline) # team member cannot create new tag in discipline

    show_assertions
    # Field labels
    assert_text I18n.t('activerecord.attributes.tag.tagable_type')
    assert_text I18n.t('activerecord.attributes.tag.parent')

    # Field data
    assert_text I18n.t('show.unassigned', model: I18n.t("activerecord.attributes.tag.tagable_type"))
    assert_text I18n.t('show.unassigned', model: I18n.t("activerecord.attributes.tag.parent"))

    # Go to project tags index and get the same show view from there.
    click_link(href: project_tags_path(@project))
    assert current_path, project_tags_path(@project)
    click_link(href: tag_path(@tag))
    assert_current_path tag_path(@tag)

    # Confirm the disciplines tag index link works.
    click_link(href: discipline_tags_path(@discipline))
    assert_current_path discipline_tags_path(@discipline)
  end

  test "team member testing prev and next in show view" do
    sign_in @team_member
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit tag_path(@tag)
    assert_current_path tag_path(@tag)

    # Header bar navigation links should include disabled prev button 
    # and working next button (only 2 tags created)
    assert_nav_button_disabled(:previous)
    assert_nav_button(:next, @tag2)

    click_link I18n.t('actions.next')
    assert_current_path tag_path(@tag2)

    # Header bar navigation links should include working prev button 
    # and disabled next button (only 2 tags created)
    assert_nav_button(:previous, @tag)
    assert_nav_button(:next, @unassigned_tag)

    click_link I18n.t('actions.previous')
    assert_current_path tag_path(@tag)
  end

  test "accredited user viewing the tag show view" do
    sign_in @accredited_user
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit tag_path(@tag)
    assert_current_path tag_path(@tag)

    # Header bar navigation links
    assert_nav_button(:index_project, path: project_tags_path(@project), label: @project.code) # Link back to project tags index
    assert_nav_button(:index_discipline, path: discipline_tags_path(@discipline), label: [@discipline.label, I18n.t("actions.index")].join(" ")) # Link back to discipline tags index - current label uses discipline.label (code), not name; see DEVELOPER_NOTES on labels/long_labels
    assert_nav_button(:edit, path: edit_tag_path(@tag)) # accredited user can edit tag
    refute_delete(tag_path(@tag)) # accredited user cannot delete tag
    assert_nav_button(:new, path: new_discipline_tag_path(@discipline)) # accredited user can create new tag in discipline
  end

  test "admin viewing the tag show view" do
    sign_in @admin
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit tag_path(@tag)
    assert_current_path tag_path(@tag)

    # Header bar navigation links
    assert_nav_button(:index_project, path: project_tags_path(@project), label: @project.code) # Link back to project tags index
    assert_nav_button(:index_discipline, path: discipline_tags_path(@discipline), label: [@discipline.label, I18n.t("actions.index")].join(" ")) # Link back to discipline tags index - current label uses discipline.label (code), not name; see DEVELOPER_NOTES on labels/long_labels
    assert_nav_button(:edit, path: edit_tag_path(@tag)) # admin can edit tag
    assert_nav_button(:delete, path: tag_path(@tag)) # admin can delete tag
    assert_nav_button(:new, path: new_discipline_tag_path(@discipline)) # admin can create new tag in discipline
  end

  test "accredited user viewing the tag new view" do
    sign_in @accredited_user
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit discipline_tags_path(@discipline)
    click_link(href: new_discipline_tag_path(@discipline))
    assert_current_path new_discipline_tag_path(@discipline)
    assert_text I18n.t("tags.new.header", discipline: @discipline.code)
    assert page.title.include?(I18n.t("tags.new.title"))

    tag_form_field_assertions

    # The tagable_type dropdown only offers this discipline's own module -
    # @discipline is Electrical, so Electrical types appear and Instrument
    # types (a different discipline's module) do not.
    assert_selector "select[name='tag[tagable_type]'] option", text: "Cable"
    assert_no_selector "select[name='tag[tagable_type]'] option", text: "Pressure gauge"
  end

  test "discipline sets the prefix schema" do
    # Additional discipline setup
    sample_disciplines_setup
    sign_in @c_user # Accredited for discipline C
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    # Test Discipline C uses default schema
    visit new_discipline_tag_path(@discipline_c)
    assert_current_path new_discipline_tag_path(@discipline_c)

    assert_selector "input[name='tag[prefix]']"
    sign_out @c_user

    sign_in @m_user # Accredited for discipline M
    # Test Discipline M uses dim1 schema
    visit new_discipline_tag_path(@discipline_m)
    assert_current_path new_discipline_tag_path(@discipline_m)

    assert_selector "select[name='tag[prefix]']"
    sign_out @m_user
    
    sign_in @p_user # Accredited for discipline P
    # Test Discipline P uses dim2 schema

    visit discipline_tags_path(@discipline_p)
    click_link(href: new_discipline_tag_path(@discipline_p))
    assert_current_path new_discipline_tag_path(@discipline_p)

    sign_out @p_user
    
    sign_in @j_user # Accredited for discipline J
    # Test Discipline J uses isa51 schema
  
    visit new_discipline_tag_path(@discipline_j)
    assert_current_path new_discipline_tag_path(@discipline_j)

    assert_selector "select[name='measured_variable']"
    assert_selector "select[name='modifier']"
    assert_selector "select[name='function']"
    assert_selector "select[name='modifier_function']"
    assert_selector "[data-tag-prefix-target='prefix'][readonly]"
    sign_out @j_user
  end

  # isa51 letters S, X, Y, Z can be either a modifier or a function - Tag#prefix_parts
  # has to look ahead at the next character to decide which when parsing an existing
  # prefix back into the edit form's dropdowns. This confirms the view renders that
  # disambiguation correctly in both directions, using real isa51 letters (A, S, T).
  test "editing an isa51 tag disambiguates a modifier/function letter correctly" do
    sample_disciplines_setup
    sign_in @j_user
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)

    # "AST": A (measured_variable) + S (modifier, confirmed because T is a valid
    # function that follows) + T (output_function).
    confirmed_modifier_tag = create(:tag, :unique_tag, discipline: @discipline_j, prefix: "AST")
    visit edit_tag_path(confirmed_modifier_tag)
    assert_current_path edit_tag_path(confirmed_modifier_tag)
    assert_equal 'A', find_field('measured_variable').value
    assert_equal 'S', find_field('modifier').value
    assert_equal 'T', find_field('function').value

    # "AS": A (measured_variable) + S - with nothing following, S cannot be a
    # modifier (no function would remain), so it must be reinterpreted as the
    # function itself, leaving modifier blank.
    reinterpreted_function_tag = create(:tag, :unique_tag, discipline: @discipline_j, prefix: "AS")
    visit edit_tag_path(reinterpreted_function_tag)
    assert_current_path edit_tag_path(reinterpreted_function_tag)
    assert_equal 'A', find_field('measured_variable').value
    assert_equal '', find_field('modifier').value
    assert_equal 'S', find_field('function').value
    sign_out @j_user
  end

  test "accredited users create new tags" do
    # Additional discipline setup
    sample_disciplines_setup
    @count = 0
    sign_in @c_user
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit new_discipline_tag_path(@discipline_c)
    assert_current_path new_discipline_tag_path(@discipline_c)

    # Build civil tag C:S-0001.A
    fill_in_tag_fields
    fill_in "tag[prefix]", with: "S"

    click_button I18n.t('actions.create')
    sleep 0.1  # Give database time to commit
    new_tag = Tag.find_by(prefix: "S", serial: @count)
    assert_current_path tag_path(new_tag)
    assert_text I18n.t("flash.create.notice", resource_name: I18n.t("activerecord.models.tag", count: 1))
    sign_out @c_user

    sign_in @m_user # Accredited for discipline M
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    # Discipline M uses dim1 schema
    visit new_discipline_tag_path(@discipline_m)
    assert_current_path new_discipline_tag_path(@discipline_m)

    fill_in_tag_fields
    select("PM", from: "tag[prefix]", match: :first)

    click_button I18n.t('actions.create')
    sleep 0.1  # Give database time to commit
    new_tag = Tag.find_by(prefix: "PM", serial: @count)
    assert_current_path tag_path(new_tag)
    assert_text I18n.t("flash.create.notice", resource_name: I18n.t("activerecord.models.tag", count: 1))
    sign_out @m_user

    sign_in @p_user # Accredited for discipline P
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit new_discipline_tag_path(@discipline_p)

    fill_in_tag_fields
    select("P", from: "part1", match: :first)
    select("M", from: "part2", match: :first)

    click_button I18n.t('actions.create')
    sleep 0.1  # Give database time to commit
    new_tag = Tag.find_by(prefix: "PM", serial: @count)
    assert_current_path tag_path(new_tag)
    assert_text I18n.t("flash.create.notice", resource_name: I18n.t("activerecord.models.tag", count: 1))
    sign_out @accredited_user

    sign_in @j_user
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit new_discipline_tag_path(@discipline_j)
    assert_current_path new_discipline_tag_path(@discipline_j)
    # Build instrument tag J:AT-0004.A
    fill_in_tag_fields
    select("A", from: "measured_variable", match: :first)
    select("T", from: "function", match: :first)

    click_button I18n.t('actions.create')
    sleep 0.1  # Give database time to commit
    new_tag = Tag.find_by(prefix: "AT", serial: @count, suffix: "A")
    assert_current_path tag_path(new_tag)
    assert_text "AT0004A"
    assert_text I18n.t("flash.create.notice", resource_name: I18n.t("activerecord.models.tag", count: 1))
    sign_out @j_user
  end

  test "accredited user edit tag with default schema" do
    sample_disciplines_setup
    c_tag = create(:tag, discipline: @discipline_c)
    @count = 10
    sign_in @c_user
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit tag_path(c_tag)
    click_link(href: edit_tag_path(c_tag))
    assert_current_path edit_tag_path(c_tag)
    assert_text I18n.t("tags.edit.header", label: c_tag.reload.long_label)
    assert page.title.include?(I18n.t("tags.edit.title"))

    # Civil (@discipline_c) has no backing module, so no tagable types are offered.
    tag_form_field_assertions(tagable_type_expected: false)
    assert_field "tag[prefix]"

    # Update the form
    fill_in "tag_notes", with: "NEW NOTES"
    click_button I18n.t('actions.update')
    sleep 1.0  # Give server time to respond
    @tag.reload
    assert_current_path tag_path(c_tag)
    assert_text "NEW NOTES"
    assert_text I18n.t("flash.update.notice", resource_name: I18n.t("activerecord.models.tag.one"))

    # Make another edit to test the show view link, and then discard
    click_link(href: edit_tag_path(c_tag))
    assert_current_path edit_tag_path(c_tag)
    fill_in "tag_serial", with: "0201"
    
    fill_in "tag_service", with: "RESTORED SERVICE"
    accept_confirm do
      click_link(text: I18n.t('actions.discard'))
    end
    c_tag.reload
    assert_current_path tag_path(c_tag)
    refute_text "RESTORED SERVICE"
  end

  test "admin destroy tag from the index view" do
    sign_in @admin
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit project_tags_path(@project)
    # Click the delete button - helper method has built in confirm.
    click_delete(tag_path(@tag))
    assert_current_path discipline_tags_path(@discipline)
    refute_selector "a[href='#{tag_path(@tag)}']"
    assert_text I18n.t("flash.destroy.notice", resource_name: I18n.t("activerecord.models.tag.one"))
  end

  test "admin destroy tag from the show view" do
    sign_in @admin

    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit tag_path(@tag)
    # Click the delete button - helper method has built in confirm.
    click_delete(tag_path(@tag))
    assert_current_path discipline_tags_path(@discipline)
    refute_selector "a[href='#{tag_path(@tag)}']"
    assert_text I18n.t("flash.destroy.notice", resource_name: I18n.t("activerecord.models.tag.one"))
  end

  # Parent hierarchy additions
  test "create new tag as child" do
    sign_in @accredited_user # Accredited for discipline E default
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit new_discipline_tag_path(@discipline)

    @count = 11
    fill_in_tag_fields
    select("PM", from: "tag[prefix]", match: :first)
    # Parent field is Tom Select-enhanced (remote search, see
    # TagsController#parent_search) - the full option list is never rendered
    # server-side, so it can't be driven via Capybara's native select().
    select_via_tom_select("tag_parent_id", with: @tag.label)

    click_button I18n.t('actions.create')
    sleep 0.1  # Give database time to commit
    new_tag = Tag.find_by(prefix: "PM", serial: @count)
    assert_current_path tag_path(new_tag)
    assert_text I18n.t("flash.create.notice", resource_name: I18n.t("activerecord.models.tag", count: 1))

    # Verify parent relationship
    assert_equal @tag.id, new_tag.parent_id

    # Associations
    # Parent collapsible card - test assumes @resource is the child tag
    @resource = new_tag
    collapsible_assertions(new_tag, :parent)
    assert_link href: tag_path(@tag)

    find_link(href: tag_path(@tag)).click
    assert_current_path tag_path(@tag)

    # Children collapsible card
    @resource = @tag
    children_collapsible_assertions(@tag, :children)
    assert_link href: tag_path(new_tag)

    sign_out @accredited_user
  end

  private

    # Views show a tag's label (the index within its long_label), never full_tag.
    def displayed_value(field)
      field == :full_tag ? @resource.label : super
    end

    def tag_form_field_assertions(tagable_type_expected: true)
      # Data fields
      assert_field "tag[stage]"
      assert_field "tag[serial]"
      assert_field "tag[suffix]"
      assert_field "tag[service]"
      assert_field "tag[notes]"
      if tagable_type_expected
        assert_selector "select[name='tag[tagable_type]']"
      else
        assert_no_selector "select[name='tag[tagable_type]']"
        assert_text I18n.t("tags.form.no_tagable_types")
      end

      # Form buttons
      assert_selector "button[type='submit']"
      assert_selector "a.btn.btn-warning", text: I18n.t('actions.discard')
    end

    def sample_disciplines_setup

      # Set up test schemata so test does not depend on constants, which will develop over time.
      default_schema = { name: "default" }
      dim1_schema = { name: "d1", type: 'dim1', prefix: { "PM": "PUMP MOTOR", "JB": "JUNCTION BOX" } }
      dim2_schema = { name: "d2", type: 'dim2', part1: { "P": "PUMP", "J": "JUNCTION" }, part2: { "M": "MOTOR", "B": "BOX" }  }
      isa51_schema = { name: "isa51" }
      
      @discipline_j = @project.disciplines.find_by(code: 'J')
      @j_user = create(:user)
      @j_user.grant(:designer, @discipline_j)
      @discipline_j.update(prefix_schema: isa51_schema)
    
      @discipline_p = @project.disciplines.find_by(code: 'P')
      @p_user = create(:user)
      @p_user.grant(:designer, @discipline_p)
      @discipline_p.update(prefix_schema: dim2_schema)
    
      @discipline_m = @project.disciplines.find_by(code: 'M')
      @m_user = create(:user)
      @m_user.grant(:designer, @discipline_m)
      @discipline_m.update(prefix_schema: dim1_schema)
    
      @discipline_c = @project.disciplines.find_by(code: 'C')
      @c_user = create(:user)
      @c_user.grant(:designer, @discipline_c)
      @discipline_c.update(prefix_schema: default_schema)
    end

    def fill_in_tag_fields
      fill_in "tag_stage", with: "1"
      fill_in "tag_serial", with: @count += 1
      fill_in "tag_suffix", with: "A"
      fill_in "tag_service", with: "TAG TEST #{@count}"
    end
end
