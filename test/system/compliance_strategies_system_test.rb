# frozen_string_literal: true
require "application_system_test_case"
require "helpers/system_test_helpers"

class ComplianceStrategiesSystemTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers
  include Warden::Test::Helpers
  include SystemTestHelpers

  setup do
    setup_projects_and_users
    @compliance_strategy = create(:compliance_strategy, name: "Simple Review", code: "simple_review")
    @workflow = create(:workflow, name: "Simple Review", code: "simple_review")
    create(:workflow_stage, workflow: @workflow, initial: true)
    @step = create(:compliance_strategy_step,
      compliance_strategy: @compliance_strategy, workflow: @workflow,
      name: "Issued for Review", position: 1)
  end

  test "admin can view the index and see a New Compliance Strategy button" do
    sign_in @admin
    visit compliance_strategies_path
    assert_text I18n.t("compliance_strategies.index.header")
    assert_link I18n.t("actions.new"), href: new_compliance_strategy_path
    assert_link @compliance_strategy.label, href: compliance_strategy_path(@compliance_strategy)
  end

  test "admin can view a compliance strategy's show page, with a link from each step to its workflow" do
    sign_in @admin
    visit compliance_strategy_path(@compliance_strategy)
    assert_text I18n.t("compliance_strategies.show.header", label: @compliance_strategy.label)
    assert_text @step.display_name

    assert_link @workflow.label, href: workflow_path(@workflow)
    assert_link I18n.t("actions.new"), href: new_compliance_strategy_step_path(@compliance_strategy)
  end

  test "admin can add a new milestone, picking its workflow from the link just added" do
    sign_in @admin
    visit compliance_strategy_path(@compliance_strategy)
    click_link I18n.t("actions.new"), href: new_compliance_strategy_step_path(@compliance_strategy)
    assert_text I18n.t("compliance_strategies.steps.new.header", compliance_strategy: @compliance_strategy.label)

    fill_in I18n.t("activerecord.attributes.compliance_strategies/step.name"), with: "Issued for Approval"
    fill_in I18n.t("activerecord.attributes.compliance_strategies/step.position"), with: "2"
    select @workflow.label, from: I18n.t("activerecord.attributes.compliance_strategies/step.workflow_id")

    assert_difference("ComplianceStrategies::Step.count", 1) do
      click_button I18n.t("actions.create")
      sleep 1.0 # Give database time to commit
    end
    assert_current_path compliance_strategy_path(@compliance_strategy)
    assert_text "Issued for Approval"
  end

  test "edit/destroy are unavailable once a doc type references the strategy" do
    discipline = @project.disciplines.first
    create(:doc_type, discipline: discipline, compliance_strategy: @compliance_strategy)

    sign_in @admin
    visit compliance_strategy_path(@compliance_strategy)
    assert_text I18n.t("compliance_strategies.locked_notice")
    assert_no_link href: edit_compliance_strategy_path(@compliance_strategy)
    refute_delete(compliance_strategy_path(@compliance_strategy))
  end

  test "a team member can view a compliance strategy but cannot edit or create one" do
    sign_in @team_member
    visit compliance_strategy_path(@compliance_strategy)
    assert_text I18n.t("compliance_strategies.show.header", label: @compliance_strategy.label)
    assert_no_link href: edit_compliance_strategy_path(@compliance_strategy)
    assert_no_link href: new_compliance_strategy_step_path(@compliance_strategy)

    visit compliance_strategies_path
    assert_no_link I18n.t("actions.new"), href: new_compliance_strategy_path
  end
end
