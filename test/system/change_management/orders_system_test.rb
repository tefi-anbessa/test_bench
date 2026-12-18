require "application_system_test_case"
require "helpers/nested_resource_system_tests"
module ChangeManagement
  class OrdersSystemTest < ApplicationSystemTestCase
    include Devise::Test::IntegrationHelpers
    include Warden::Test::Helpers
    include ActionView::Helpers::NumberHelper
    include NestedResourceSystemTests

    # These two generic tests assume every nested resource has a "New"
    # link reachable directly from its own index/show page - not true
    # here (see orders/index.html.erb's own comment: an Order can only
    # be raised by approving a Proposal). Undefined rather than
    # overridden as a no-op, same idiom as proposal_policy_test.rb's own
    # undef_method calls.
    undef_method :test_accredited_user_navigating_to_resource_new_view_from_show
    undef_method :test_admin_navigating_to_resource_new_view_from_index

    # The only two routes that actually vary by nesting type - everything
    # else (content check, show, new, edit, update, delete) is handled
    # generically by NestedResourceSystemTests.
    def resource_index_path
      project_change_management_orders_path(@project)
    end

    def new_resource_path
      new_project_change_management_order_path(@project)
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
      # Order.workflow_candidates(current_project) - the standard seeded
      # Workflow (db/seeds/change_management.rb) plus any project clone.
      # The test DB isn't seeded, so create the standard one here
      # directly, self-contained, same idiom as other factories' own
      # "build a real workflow with an initial stage" pattern.
      workflow = Workflow.find_or_create_by!(code: ChangeManagement::Order::STANDARD_WORKFLOW_CODE, project: nil) do |wf|
        wf.name = "Change Order Implementation"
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
      @resource_index_header = I18n.t("change_management.orders.index.header", scope_text: [I18n.t('activerecord.models.project.one'), @project.label].join(': '))
      @resource_index_title = I18n.t("change_management.orders.index.title")

      # List fields that should appear in index.
      # The generator will include test for sort link header for each included field,
      # and test for an appropriate value field for the type.
      @index_fields = %i[proposal description]

      # List index fields that should have ransack search capability.
      # The generator will only build and test for "contains" predicates (_cont).
      # Don't include numeric or date fields here, add model specific tests for these later in this file if required.
      @search_fields = %i[description]

      # List all attribute fields that should appear in show.
      @show_fields = %i[description]

      # List all associations that should have a collapsible card on the show view.
      @show_associations = %i[proposal]

      # List all fields that should appear in forms (usually all).
      # New and edit required separately because some models have read only fields that can't be edited.
      # Set a differrent valid value for the field if it is required to be unique, otherwise set nil for factory default.
      # workflow is a hand-added field the generator never knew about
      # (see .claude/plans/change-management-engine.md) - required on
      # the form. No proposal here - unlike every other :reference field,
      # it's never a <select> at all (see the form partial's own
      # comment) - it's always prefilled read-only via the proposal_id
      # query param a real "Approved to raise an Order" link carries, so
      # field_form_new/edit_assertions' own :reference case (which
      # expects a select) doesn't apply to it. See the overridden
      # test_accredited_user_create_resource below for the one case (a
      # real submission) that can't just skip it.
      @new_fields = { workflow: nil, description: nil }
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
    # macro - see proposals_system_test.rb's own override for why a
    # plain def is needed here). The generic version visits a bare
    # new_resource_path and expects to fill in every :reference field
    # via a <select>, proposal included. proposal_id is never choosable
    # that way here (see the form partial's own comment) - a real Order
    # can only be created by visiting with a proposal_id query param,
    # exactly as the "Approved to raise an Order" link on a Proposal's
    # own show page provides (see proposals_system_test.rb's own
    # "converting a proposal to an order" for that link's full,
    # policy-gated coverage). This proves an accredited user can still
    # complete the rest of the form once they arrive via it.
    def test_accredited_user_create_resource
      request = create(:change_management_request, project: @project)
      proposal = create(:change_management_proposal, request: request, project: @project)
      sign_in @accredited_user
      ApplicationController.any_instance.stubs(:current_project).returns(@project)
      visit new_project_change_management_order_path(@project, proposal_id: proposal.id)
      assert_current_path new_project_change_management_order_path(@project, proposal_id: proposal.id)

      new_resource_form_assertions
      fill_in_resource_fields
      assert_difference -> { resource_class.count }, 1 do
        click_button create_button_label
        sleep 1.0
      end
      new_resource = resource_class.last
      assert_current_path resource_path(new_resource)
      assert_equal proposal, new_resource.proposal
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

    # Coverage for .claude/plans/change-management-engine.md Section 4 -
    # @available_transitions was computed by OrdersController#show but
    # never rendered anywhere, so there was no UI at all to fire a
    # workflow transition (begin implementation/cancel/etc.) on an Order.
    # Mirrors proposals_system_test.rb's own pair of transition tests -
    # see their comments for the full rationale.
    test "firing a workflow transition from an order's show page" do
      in_progress_stage = create(:workflow_stage, workflow: @resource.workflow, name: "In Progress", position: 1)
      transition = create(:workflow_transition, from_stage: @resource.current_stage, to_stage: in_progress_stage,
        name: "Begin Implementation", comment_required: false)
      admin = create(:user, :admin)

      sign_in admin
      ApplicationController.any_instance.stubs(:current_project).returns(@project)
      visit change_management_order_path(@resource)

      click_button transition.display_name

      # Wait for the post-transition redirect to actually land before
      # touching the DB directly below - the success flash text is
      # unique to this one outcome, unlike transition.display_name alone
      # (also the pre-click button's own label).
      assert_text I18n.t("flash.transition.notice", transition: transition.display_name)

      assert_equal in_progress_stage, @resource.reload.current_stage
    end

    test "firing a workflow transition that requires a comment, without one" do
      cancelled_stage = create(:workflow_stage, workflow: @resource.workflow, name: "Cancelled", position: 2)
      transition = create(:workflow_transition, from_stage: @resource.current_stage, to_stage: cancelled_stage,
        name: "Cancel", comment_required: true)
      admin = create(:user, :admin)

      sign_in admin
      ApplicationController.any_instance.stubs(:current_project).returns(@project)
      visit change_management_order_path(@resource)

      click_button transition.display_name

      assert_text I18n.t("flash.transition.alert_missing_comment", transition: transition.display_name)
      assert_not_equal cancelled_stage, @resource.reload.current_stage
    end

    private

      # change_management's new forms all read "Submit", not "Create"
      # (see app/views/change_management/orders/new.html.erb).
      def create_button_label
        I18n.t('actions.submit')
      end
  end
end
