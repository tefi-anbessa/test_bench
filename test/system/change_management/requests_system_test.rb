require "application_system_test_case"
require "helpers/system_test_helpers"
module ChangeManagement
  class RequestsSystemTest < ApplicationSystemTestCase
    include Devise::Test::IntegrationHelpers
    include Warden::Test::Helpers
    include ActionView::Helpers::NumberHelper
    include SystemTestHelpers

    setup do
      setup_model_specific_data
    end

    def setup_model_specific_data
      # List fields that should appear in index.
      # The generator will include test for sort link header for each column,
      # and try to find an appropriate value field for the type.
      @index_fields = %w[]

      # List index fields that should have ransack search capability.
      # The generator will only test for "contains" fields (_cont).
      # Don't include numeric or date fields, add model specific tests for these later in this file.
      @search_fields = %w[]

      # List all fields that should appear in show (should be all)
      @show_fields = %w[]

      # List all fields that should appear in forms (should be all)
      @form_fields = %w[]
    end

    # Regression test for a bug in app/helpers/navigation_helper.rb's
    # version_path_for/restore_version_path_for: polymorphic_path(record,
    # action: ...) always builds the *plural* route-key-based helper name
    # for any action other than "new" (Rails' own
    # ActionDispatch::Routing::PolymorphicRoutes::HelperMethodBuilder.build),
    # but every show_version/restore_version route in this app (a `member
    # do ... end` block) is named with the model's *singular* route key -
    # e.g. restore_version_change_management_request, never
    # restore_version_change_management_requests. The mismatch only
    # surfaces once a genuinely historical version is rendered (a version
    # with a later one superseding it - see
    # PaperTrailHistory#snapshot_as_of), which is also the only path that
    # renders the restore button at all - so it went uncaught everywhere
    # in the app (confirmed: the same crash reproduces for Tag and
    # Electrical::Demand, not just this model), since
    # ActionController::TestCase doesn't render views by default.
    test "viewing and restoring a past version of a request" do
      create(:swatch, name: "app_theme")
      project = create(:project)
      admin = create(:user, :admin)
      request = create(:change_management_request, project: project)

      with_versioning do
        request.update!(summary: "First revision")
        request.update!(summary: "Second revision")
      end
      # The oldest version - genuinely historical, since a later one
      # supersedes it - is the one case that renders the restore button
      # (see PaperTrailHistory#snapshot_as_of). snapshot_as_of(version)
      # is the state immediately AFTER that version was applied, so the
      # oldest version's own snapshot is "First revision", not the
      # original (pre-tracking) summary.
      oldest_version = request.versions.first

      sign_in admin
      ApplicationController.any_instance.stubs(:current_project).returns(project)
      visit change_management_request_path(request)

      # The collapsible header is a styled div (role="button"), not a
      # real <a>/<button> element - click_on wouldn't match it.
      find("#request_versions_header").click
      # Both versions can render the exact same formatted timestamp text
      # (sub-second creation, no finer granularity in the :default format)
      # - match by href, not visible text, to reliably hit the oldest one
      # specifically, not whichever happens to come first in the DOM.
      find("a[href='#{version_change_management_request_path(request, version_id: oldest_version.id)}']").click

      assert_current_path version_change_management_request_path(request, version_id: oldest_version.id)
      assert_selector ".alert-warning"
      assert_text "First revision"

      accept_confirm { click_button I18n.t("actions.restore") }

      assert_current_path change_management_request_path(request)
      assert_equal "First revision", request.reload.summary
    end

    # Regression/coverage test for .claude/plans/change-management-engine.md
    # Section 4a: Request#show previously had no link to its Proposal at
    # all - neither a "Convert to Proposal" call-to-action nor a jump
    # link to an existing one - and NestedResourcesController#new_resource
    # builds the new record with a plain .build() (no attributes), so a
    # request_id query param on that link would have been silently
    # ignored without ProposalsController#after_build_hook.
    #
    # "Approved to raise a Proposal" is itself a real Workflows::Transition
    # (WorkflowProgressable#workflow_action - see
    # ChangeManagement::Request's own declaration) - its button comes
    # from the same shared transitions partial as Reject, authorized
    # the same way (Workflows::TransitionPolicy#perform?), not a
    # bespoke ProposalPolicy check. Submitting the new-Proposal form it
    # links to is what actually completes the move
    # (ChangeManagement::Proposal's own completes_parent_transition).
    test "converting a change request to a proposal" do
      create(:swatch, name: "app_theme")
      project = create(:project)
      project_manager = create(:user)
      project_manager.grant(:project_manager, project)
      team_member = create(:user)
      team_member.grant(:team_member, project)

      intake_workflow = create(:workflow)
      pending_stage = create(:workflow_stage, workflow: intake_workflow, initial: true,
        required_role_scope: "project", required_role: "project_manager")
      approved_stage = create(:workflow_stage, workflow: intake_workflow, code: "approved")
      approve_transition = create(:workflow_transition, from_stage: pending_stage, to_stage: approved_stage,
        name: "Approved to raise a Proposal", code: "approve_to_proposal")
      request = create(:change_management_request, project: project, workflow: intake_workflow)

      # The real new/edit form's workflow_id select only offers
      # Proposal.workflow_candidates(current_project) - the standard
      # seeded Workflow (db/seeds/change_management.rb). The test DB
      # isn't seeded, so create it directly, same idiom as
      # proposals_system_test.rb's own setup.
      proposal_workflow = Workflow.find_or_create_by!(code: ChangeManagement::Proposal::STANDARD_WORKFLOW_CODE, project: nil) do |wf|
        wf.name = "Change Proposal Review"
      end
      proposal_workflow.stages.create!(name: "Start", position: 0, initial: true) if proposal_workflow.stages.none?

      ApplicationController.any_instance.stubs(:current_project).returns(project)
      advance_label = approve_transition.display_name

      # Only a project_manager/admin may fire this transition (its stage
      # is project_manager/project-scoped - see setup above) - a plain
      # team member must not see the button at all.
      sign_in team_member
      visit change_management_request_path(request)
      refute_selector "a", text: advance_label

      sign_in project_manager
      visit change_management_request_path(request)
      click_link advance_label

      assert_current_path new_project_change_management_proposal_path(project, request_id: request.id)
      # Proves after_build_hook actually ran - the request_id query param
      # is prefilled and submitted via a hidden field (request_id is
      # never a choice on this form - see the form partial's own
      # comment), with the originating CR itself shown as the same
      # collapsible card used on the show view, so its title/reason/
      # summary are available for reference while drafting the CP.
      collapsible_assertions(ChangeManagement::Proposal.new(request: request), :request)
      assert_equal request.id.to_s,
        find("input[name='change_management_proposal[request_id]']", visible: false).value

      discipline = project.disciplines.first
      select "#{discipline.code}: #{discipline.display_name}",
        from: I18n.t("activerecord.attributes.change_management/proposal.discipline_id")
      select proposal_workflow.label,
        from: I18n.t("activerecord.attributes.change_management/proposal.workflow_id")
      click_button I18n.t("actions.submit")

      # Wait for the post-create redirect to actually land before
      # touching the DB directly below - click_button returns as soon
      # as the click is dispatched, not once the resulting request
      # (create + redirect) has finished, so querying the DB
      # immediately after is a race against the browser's own
      # navigation.
      assert_current_path %r{\A/en/change_management/proposals/\d+\z}

      proposal = ChangeManagement::Proposal.last
      assert_equal request, proposal.request
      assert_equal approved_stage, request.reload.current_stage

      # Once the Proposal exists, the button is replaced by a jump link
      # to it - both for the project_manager who just created it...
      visit change_management_request_path(request)
      assert_link proposal.label
      refute_selector "a", text: advance_label

      # ...and for the team member who couldn't create one.
      sign_in team_member
      visit change_management_request_path(request)
      assert_link proposal.label
    end

    # Coverage for the generalized Workflows::Stage#required_role_scope
    # (see app/policies/workflows/transition_policy.rb) - the standard
    # "change_request_intake" workflow's own "Reject" transition is
    # project_manager-scoped, not discipline-scoped (Request has no
    # discipline at all), which only works once that generalization is
    # in place.
    test "rejecting a change request" do
      create(:swatch, name: "app_theme")
      project = create(:project)
      project_manager = create(:user)
      project_manager.grant(:project_manager, project)
      team_member = create(:user)
      team_member.grant(:team_member, project)

      intake_workflow = create(:workflow)
      pending_stage = create(:workflow_stage, workflow: intake_workflow, initial: true,
        required_role_scope: "project", required_role: "project_manager")
      rejected_stage = create(:workflow_stage, workflow: intake_workflow, code: "rejected")
      reject_transition = create(:workflow_transition, from_stage: pending_stage, to_stage: rejected_stage,
        name: "Reject", comment_required: true)
      request = create(:change_management_request, project: project, workflow: intake_workflow)

      ApplicationController.any_instance.stubs(:current_project).returns(project)

      # A plain team member isn't project_manager/admin - @available_transitions
      # (RequestsController#show) is pre-filtered by the same
      # TransitionPolicy#perform? check firing itself uses, so the
      # button doesn't render for them at all.
      sign_in team_member
      visit change_management_request_path(request)
      refute_selector :button, reject_transition.display_name

      sign_in project_manager
      visit change_management_request_path(request)
      click_button reject_transition.display_name
      assert_text I18n.t("flash.transition.alert_missing_comment", transition: reject_transition.display_name)
      refute_equal rejected_stage, request.reload.current_stage

      fill_in I18n.t("show.transition_comment_placeholder"), with: "No longer needed"
      click_button reject_transition.display_name
      assert_text I18n.t("flash.transition.notice", transition: reject_transition.display_name)
      assert_equal rejected_stage, request.reload.current_stage

      # Once rejected, there's nothing left to advance - the rejected
      # stage has no outgoing transitions, so @available_transitions is
      # empty and the shared partial renders nothing further.
      visit change_management_request_path(request)
      assert_text I18n.t("workflow.stage.name.rejected")
    end
  end
end
