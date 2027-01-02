# frozen_string_literal: true
require "application_system_test_case"
require "helpers/discipline_resource_system_tests"
class DocTypesSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers
  include Warden::Test::Helpers
  include ActionView::Helpers::NumberHelper
  include DisciplineResourceSystemTests

  setup do
    setup_common_data
    setup_model_specific_data
  end

  def setup_model_specific_data
    @accredited_user.grant(:data_controller, @project)
    @resource = create(:doc_type, discipline: @discipline)
    # Factory should sequence code
    @resource2 = create(:doc_type, discipline: @discipline)
    @discipline_resource_index_header = I18n.t('doc_types.index.header', 
      scope_text: [@discipline.project.code, I18n.t("activerecord.models.discipline.one"), @discipline.long_label].join(' '))
    @project_resource_index_header = I18n.t('doc_types.index.header', 
      scope_text: [I18n.t("activerecord.models.project.one"), @project.label].join(': '))
    @project_resource_index_title = @discipline_resource_index_title = I18n.t('doc_types.index.title')
    # List fields that should appear in index.
    # The generator will include test for sort link header for each column,
    # and try to find an appropriate value field for the type.
    @index_fields = %i[code name description storage_type]

    # List index fields that should have ransack search capability.
    # The generator will only test for "contains" fields (_cont).
    # Don't include numeric or date fields, add model specific tests for these later in this file.
    @search_fields = %i[code name description storage_type]

    # List all fields that should appear in show (should be all)
    @show_fields = %i[code name description storage_type]

    # List all associations that should have a collapsible card on the show view
    @show_associations = []

    # List all fields that should appear in forms (usually all).
    # New and edit required separately because some models have read only fields that can't be edited.
    # Set a valid value for each field if required to be unique, set nil for factory default.
    # Document model has its own way to ensure uniqueness by setting serial internally.
    @new_fields = {code: @resource2.code.succ, name: nil, description: nil, storage_type: nil}
    # code is read-only once created - shown disabled on the edit form
    @edit_fields = {name: nil, description: nil}

    # Set an attribute/s to be modified in edit test
    # Only working with text fields at present
    @edit_attributes = { description: "REVISED FOR TEST" }
  end
  
  def fill_in_model_specific_fields
    find("select[name='doc_type[compliance_strategy_id]'] option[value='#{@resource.compliance_strategy_id}']").select_option
  end

  test "model specific test setup is valid" do
    assert @resource2.code > @resource.code
  end

  # team_member cannot see doc_types except in selectors.
  undef test_team_member_navigating_to_project_resource_index

  def test_team_member_navigating_to_project_resource_index
    @team_member.grant(:data_controller, @project)
    sign_in @team_member
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    visit project_path(@project)
    assert_current_path project_path(@project)
    click_link(href: project_resource_index_path(@project))
    assert_current_path project_resource_index_path(@project)
    
    project_resource_index_assertions
    # Variable assertions
    assert_selector "a[href='#{project_path(@project)}']" # Link back to project show view
    refute_selector "a[href='#{new_discipline_resource_path(@discipline)}']" # Link to new resource
    assert_selector "a[href='#{resource_path(@resource)}']" # Link to resource show view
    assert_selector "a[href='#{edit_resource_path(@resource)}']" # document controller can edit resource
    refute_selector "a[href='#{resource_path(@resource)}'][data-method='delete']" # document controller cannot delete resource
    # Compliance strategy: a plain label, not sortable (its translated
    # name can't be sorted in the database)
    assert_text @resource.compliance_strategy.label
    refute_selector "a[href*='q%5Bs%5D=compliance_strategy']"
  end
  undef test_team_member_navigating_to_discipline_resource_index
  undef test_team_member_navigating_to_resource_show_view

end
