require "application_system_test_case"
require "helpers/nested_resource_system_tests"
module ChangeManagement
  class ProposalsSystemTest < ApplicationSystemTestCase
    include Devise::Test::IntegrationHelpers
    include Warden::Test::Helpers
    include ActionView::Helpers::NumberHelper
    include NestedResourceSystemTests

    # The only two routes that actually vary by nesting type - everything
    # else (content check, show, new, edit, update, delete) is handled
    # generically by NestedResourceSystemTests.
    def resource_index_path
      project_change_management_proposals_path(@project)
    end

    def new_resource_path
      new_project_change_management_proposal_path(@project)
    end

    setup do
      setup_common_data
      # Reuse the project-scoped tiers setup_projects_and_users already
      # created - this resource isn't discipline-scoped, so there's no
      # functional role to grant a separate accredited_user.
      @accredited_user = @project_manager
      @admin = @project_admin
      setup_model_specific_data
    end

    def setup_model_specific_data
      # The real new/edit form's workflow_id select only offers
      # Proposal.workflow_candidates(current_project) - the standard
      # seeded Workflow (db/seeds/change_management.rb) plus any project
      # clone. The test DB isn't seeded, so create the standard one here
      # directly, self-contained, same idiom as other factories' own
      # "build a real workflow with an initial stage" pattern.
      workflow = Workflow.find_or_create_by!(code: ChangeManagement::Proposal::STANDARD_WORKFLOW_CODE, project: nil) do |wf|
        wf.name = "Change Proposal Review"
      end
      workflow.stages.create!(name: "Start", position: 0, initial: true) if workflow.stages.none?

      setup_nested_resources(:project, @project)
      # @resource/@resource2 otherwise get the factory's own self-
      # contained random-code workflow, which workflow_candidates (and
      # so the edit form's own select) would never offer - force them
      # onto the standard one instead, so @edit_fields (reusing
      # @resource.workflow as its "keep the existing value" default) can
      # actually select it back.
      [@resource, @resource2].each { |r| r.update_columns(workflow_id: workflow.id, current_stage_id: workflow.initial_stage.id) }
      @resource_index_header = I18n.t("change_management.proposals.index.header", scope_text: [I18n.t('activerecord.models.project.one'), @project.label].join(': '))
      @resource_index_title = I18n.t("change_management.proposals.index.title")

      # List fields that should appear in index.
      # The generator will include test for sort link header for each included field,
      # and test for an appropriate value field for the type.
      @index_fields = %i[request description cost_benefit_analysis risk_assessment engineering_design]

      # List index fields that should have ransack search capability.
      # The generator will only build and test for "contains" predicates (_cont).
      # Don't include numeric or date fields here, add model specific tests for these later in this file if required.
      @search_fields = %i[description cost_benefit_analysis risk_assessment engineering_design]

      # List all attribute fields that should appear in show.
      @show_fields = %i[description cost_benefit_analysis risk_assessment engineering_design]

      # List all associations that should have a collapsible card on the show view.
      @show_associations = %i[request]

      # List all fields that should appear in forms (usually all).
      # New and edit required separately because some models have read only fields that can't be edited.
      # Set a differrent valid value for the field if it is required to be unique, otherwise set nil for factory default.
      # discipline/workflow are hand-added fields the generator never knew
      # about (see .claude/plans/change-management-engine.md) - required
      # on the form, so they must be filled in here too. request must be
      # a fresh, not-yet-used one - request is unique, and @resource's
      # own (the factory default a nil value would otherwise reuse) is
      # already taken.
      @new_fields = { request: create(:change_management_request, project: @project), discipline: nil,
        workflow: nil, description: nil, cost_benefit_analysis: nil, risk_assessment: nil,
        engineering_design: nil }
      @edit_fields = @new_fields

      # Set an attribute/s to be modified in edit test.
      @edit_attributes = { description: "REVISED FOR TEST" }
    end

    def fill_in_model_specific_fields
      # Code for filling in any fields that don't follow the assumed pattern of the field type.
      # E.g. numeric fields with a drop down selector.
    end
  end
end
