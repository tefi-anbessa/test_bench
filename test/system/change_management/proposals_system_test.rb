require "application_system_test_case"
require "helpers/nested_resource_system_tests"
module ChangeManagement
  class ProposalsSystemTest < ApplicationSystemTestCase
    include Devise::Test::IntegrationHelpers
    include Warden::Test::Helpers
    include ActionView::Helpers::NumberHelper
    include NestedResourceSystemTests

    # These two generic tests assume every nested resource has a "New"
    # link reachable directly from its own index/show page - not true
    # here (see proposals/index.html.erb's own comment: a Proposal can
    # only be raised by converting an approved Request). Undefined
    # rather than overridden as a no-op, same idiom as
    # proposal_policy_test.rb's own undef_method calls.
    undef_method :test_accredited_user_navigating_to_resource_new_view_from_show
    undef_method :test_admin_navigating_to_resource_new_view_from_index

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
      # on the form, so they must be filled in here too. No request here -
      # unlike every other :reference field, it's never a <select> at all
      # (see the form partial's own comment) - it's always prefilled
      # read-only via the request_id query param a real "Approved to
      # raise a Proposal" link carries, so field_form_new/edit_assertions'
      # own :reference case (which expects a select) doesn't apply to it.
      # See the overridden test_accredited_user_create_resource below for
      # the one case (a real submission) that can't just skip it.
      @new_fields = { discipline: nil,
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

    # Overrides NestedResourceSystemTests' own generic
    # test_accredited_user_create_resource (a plain def, not the `test`
    # macro - that macro raises if the method already exists anywhere in
    # the ancestry, which it does here via the included module; a plain
    # def just overrides it the ordinary Ruby way). The generic version
    # visits a bare new_resource_path and expects to fill in every
    # :reference field via a <select>, request included. request_id is
    # never choosable that way here (see the form partial's own comment)
    # - a real Proposal can only be created by visiting with a
    # request_id query param, exactly as the "Approved to raise a
    # Proposal" link on a Request's own show page provides (see
    # requests_system_test.rb's own "converting a change request to a
    # proposal" for that link's full, policy-gated coverage). This
    # proves an accredited user can still complete the rest of the form
    # once they arrive via it.
    def test_accredited_user_create_resource
      request = create(:change_management_request, project: @project)
      sign_in @accredited_user
      ApplicationController.any_instance.stubs(:current_project).returns(@project)
      visit new_project_change_management_proposal_path(@project, request_id: request.id)
      assert_current_path new_project_change_management_proposal_path(@project, request_id: request.id)

      new_resource_form_assertions
      fill_in_resource_fields
      assert_difference -> { resource_class.count }, 1 do
        click_button create_button_label
        sleep 1.0
      end
      new_resource = resource_class.last
      assert_current_path resource_path(new_resource)
      assert_equal request, new_resource.request
    end

    # Overrides NestedResourceSystemTests' own generic
    # test_accredited_user_view_index/test_admin_view_index/
    # test_accredited_user_resource_show_view/test_admin_resource_show_view
    # - identical except for dropping each one's own
    # assert_nav_button(:new, ...) line, since there is no such button
    # here (see the undef_method comment above).
    def test_accredited_user_view_index
      sign_in @accredited_user
      ApplicationController.any_instance.stubs(:current_project).returns(@project)
      visit resource_index_path
      assert_current_path resource_index_path

      resource_index_assertions
      refute_selector "a[href='#{new_resource_path}']"
      assert_nav_button(:edit, @resource, path: edit_resource_path(@resource))
      refute_delete(resource_path(@resource))
    end

    def test_admin_view_index
      sign_in @admin
      ApplicationController.any_instance.stubs(:current_project).returns(@project)
      visit resource_index_path
      assert_current_path resource_index_path

      resource_index_assertions
      refute_selector "a[href='#{new_resource_path}']"
      assert_nav_button(:edit, @resource, path: edit_resource_path(@resource))
      assert_nav_button(:delete, @resource, icon_only: true)
    end

    def test_accredited_user_resource_show_view
      sign_in @accredited_user
      ApplicationController.any_instance.stubs(:current_project).returns(@project)
      visit resource_path(@resource)
      assert_current_path resource_path(@resource)

      show_assertions
      assert_nav_button(:edit, @resource, path: edit_resource_path(@resource))
      refute_delete(resource_path(@resource))
      refute_selector "a[href='#{new_resource_path}']"
    end

    def test_admin_resource_show_view
      sign_in @admin
      ApplicationController.any_instance.stubs(:current_project).returns(@project)
      visit resource_path(@resource)
      assert_current_path resource_path(@resource)

      show_assertions
      assert_nav_button(:edit, @resource, path: edit_resource_path(@resource))
      assert_nav_button(:delete, @resource)
      refute_selector "a[href='#{new_resource_path}']"
    end

    # Coverage for .claude/plans/change-management-engine.md Section 4a -
    # Proposal#show previously had no link to its Order at all. Mirrors
    # requests_system_test.rb's own "converting a change request to a
    # proposal" test - see its comment for the full rationale.
    #
    # "Approved to raise an Order" is itself a real Workflows::Transition
    # (WorkflowProgressable#workflow_action - see
    # ChangeManagement::Proposal's own declaration) - its button comes
    # from the same shared transitions partial as any other transition,
    # authorized the same way (Workflows::TransitionPolicy#perform?), not
    # a bespoke OrderPolicy#new? check. Submitting the new-Order form it
    # links to is what actually completes the move
    # (ChangeManagement::Order's own completes_parent_transition).
    test "converting a proposal to an order" do
      review_workflow = create(:workflow)
      approved_stage = create(:workflow_stage, workflow: review_workflow, initial: true,
        required_role_scope: "project", required_role: "project_manager")
      order_raised_stage = create(:workflow_stage, workflow: review_workflow, code: "order_raised")
      approve_transition = create(:workflow_transition, from_stage: approved_stage, to_stage: order_raised_stage,
        name: "Approved to raise an Order", code: "approve_to_order")
      request = create(:change_management_request, project: @project)
      proposal = create(:change_management_proposal, request: request, project: @project, workflow: review_workflow)

      # Order.workflow_candidates offers Order's own standard workflow
      # (change_order_implementation), not the proposal's own review
      # workflow. This test file never creates it (only
      # orders_system_test.rb's own setup does) - create it here too,
      # before visiting the new form, so the workflow_id select actually
      # offers it (the controller reads candidates at request time).
      order_workflow = Workflow.find_or_create_by!(code: ChangeManagement::Order::STANDARD_WORKFLOW_CODE, project: nil) do |wf|
        wf.name = "Change Order Implementation"
      end
      order_workflow.stages.create!(name: "Start", position: 0, initial: true) if order_workflow.stages.none?

      ApplicationController.any_instance.stubs(:current_project).returns(@project)
      advance_label = approve_transition.display_name

      # Only a project_manager/admin may fire this transition (its stage
      # is project_manager/project-scoped - see setup above) - a plain
      # team member must not see the button at all.
      sign_in @team_member
      visit change_management_proposal_path(proposal)
      refute_selector "a", text: advance_label

      sign_in @project_manager
      visit change_management_proposal_path(proposal)
      click_link advance_label

      assert_current_path new_project_change_management_order_path(@project, proposal_id: proposal.id)
      # Proves after_build_hook actually ran - the proposal_id query
      # param is prefilled and submitted via a hidden field (proposal_id
      # is never a choice on this form - see the form partial's own
      # comment), with the originating CP itself shown as the same
      # collapsible card used on the show view.
      collapsible_assertions(ChangeManagement::Order.new(proposal: proposal), :proposal)
      assert_equal proposal.id.to_s,
        find("input[name='change_management_order[proposal_id]']", visible: false).value

      select order_workflow.label,
        from: I18n.t("activerecord.attributes.change_management/order.workflow_id")
      click_button I18n.t("actions.submit")

      # Wait for the post-create redirect to actually land before
      # touching the DB directly below - see the analogous comment in
      # requests_system_test.rb's own conversion test.
      assert_current_path %r{\A/en/change_management/orders/\d+\z}

      order = ChangeManagement::Order.last
      assert_equal proposal, order.proposal
      assert_equal order_raised_stage, proposal.reload.current_stage

      # Once the Order exists, the button is replaced by a jump link to
      # it - both for the project_manager who just created it...
      visit change_management_proposal_path(proposal)
      assert_link order.label
      refute_selector "a", text: advance_label

      # ...and for the team member who couldn't create one.
      sign_in @team_member
      visit change_management_proposal_path(proposal)
      assert_link order.label
    end

    # Coverage for .claude/plans/change-management-engine.md Section 4 -
    # @available_transitions was computed by ProposalsController#show but
    # never rendered anywhere, so there was no UI at all to fire a
    # workflow transition (approve/reject/etc.) on a Proposal.
    test "firing a workflow transition from a proposal's show page" do
      # @resource's workflow already has a single "Start" initial stage
      # (see setup_model_specific_data) and @resource.current_stage is
      # already set to it - add a real transition onto that same stage,
      # rather than building a whole separate workflow.
      approved_stage = create(:workflow_stage, workflow: @resource.workflow, name: "Approved", position: 1)
      transition = create(:workflow_transition, from_stage: @resource.current_stage, to_stage: approved_stage,
        name: "Approve", comment_required: false)
      # Admin bypasses the required_role/discipline check entirely (see
      # Workflows::TransitionPolicy#perform?) - simplest way to exercise
      # the firing UI without also wiring up a discipline-scoped role.
      admin = create(:user, :admin)

      sign_in admin
      ApplicationController.any_instance.stubs(:current_project).returns(@project)
      visit change_management_proposal_path(@resource)

      click_button transition.display_name

      # Wait for the post-transition redirect to actually land before
      # touching the DB directly below - same race as the "converting"
      # tests' own comment. The success flash text is unique to this
      # one outcome (as opposed to e.g. asserting on transition.display_name
      # alone, which is also the pre-click button's own label, so it
      # wouldn't reliably prove the POST had completed).
      assert_text I18n.t("flash.transition.notice", transition: transition.display_name)

      assert_equal approved_stage, @resource.reload.current_stage
    end

    # A transition whose stage sets comment_required: true (see
    # db/seeds/change_management.rb's reject/request_revision/cancel)
    # must be rejected without one - WorkflowTransitionActions re-renders
    # the show page with an alert, the record doesn't move.
    test "firing a workflow transition that requires a comment, without one" do
      rejected_stage = create(:workflow_stage, workflow: @resource.workflow, name: "Rejected", position: 2)
      transition = create(:workflow_transition, from_stage: @resource.current_stage, to_stage: rejected_stage,
        name: "Reject", comment_required: true)
      admin = create(:user, :admin)

      sign_in admin
      ApplicationController.any_instance.stubs(:current_project).returns(@project)
      visit change_management_proposal_path(@resource)

      click_button transition.display_name

      assert_current_path change_management_proposal_path(@resource)
      assert_text I18n.t("flash.transition.alert_missing_comment", transition: transition.display_name)
      assert_not_equal rejected_stage, @resource.reload.current_stage
    end

    private

      # change_management's new forms all read "Submit", not "Create"
      # (see app/views/change_management/proposals/new.html.erb).
      def create_button_label
        I18n.t('actions.submit')
      end
  end
end
