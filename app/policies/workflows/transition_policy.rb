# frozen_string_literal: true

# Authorizes firing a specific Workflows::Transition on a specific
# issuable - a narrower, additional check alongside whatever document/
# record-level policy already gates ordinary access (e.g. IssuePolicy/
# DocumentPolicy). The required role is a property of the transition's
# from_stage, not the transition itself (see Workflows::Stage#required_role),
# so this is checked against a [issuable, transition] pair rather than a
# single record - Pundit's `[a, b]` array convenience is for namespacing
# (`[:admin, post]` -> `Admin::PostPolicy`), not for combining two
# unrelated records, so callers use the existing
# `policy_for(record, policy_class)` helper (ApplicationController) rather
# than the raising `authorize` helper, which would otherwise hand Pundit's
# NotAuthorizedError the array itself as `record` - see
# IssuesController#perform_transition for why that matters:
#
#   policy_for([@issue, @transition], Workflows::TransitionPolicy).perform?
#
# new?/create?/edit?/update?/destroy? below are the unrelated, ordinary
# half of this same policy - gating admin CRUD on the transition
# *definition* itself (managed inline on its Workflow's show page), called
# the normal Pundit way (`authorize @transition`) with a plain instance as
# `record`, never the [issuable, transition] array perform? expects. The
# two never collide because nothing calls them through the same path.
class Workflows::TransitionPolicy < ApplicationPolicy
  # No real restriction - a transition isn't independently browsable (see
  # class comment), but policy_scope still needs a Scope defined to
  # resolve a single record by id in Workflows::TransitionsController#set_transition.
  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.all
    end
  end

  # Reuses the exact role-scoping idiom
  # DisciplineResourcePolicy#user_is_accredited? already uses
  # (user.has_role?(role, record.discipline)), just resolving the
  # discipline from the stage's discipline_code (against the issuable's
  # own project) when it pins one, rather than always from the issuable.
  #
  # A project-scoped role always covers every discipline, so it's tried
  # first regardless of the stage's own required_role_scope - harmless
  # for a discipline-only role name (e.g. "designer"), since no Role row
  # naming it against a Project can ever exist. Only once that fails do
  # we fall back to the discipline-scoped check - and only when the stage
  # itself is discipline-scoped: a project-scoped stage
  # (required_role_scope: "project" - ChangeManagement::Request's own
  # intake workflow, whose "Reject" needs project_manager/admin, not any
  # discipline role) has no discipline check to fall back to at all, and
  # Request doesn't even implement #discipline to resolve one against.
  def perform?
    return false if user.nil?
    issuable, transition = record
    return false if issuable.nil? || transition.nil? || issuable.current_stage.nil?
    stage = transition.from_stage
    return false unless stage.id == issuable.current_stage_id
    role = stage.required_role
    has_required_role = user.has_role?(role, issuable.project)
    has_required_role ||= user.has_role?(role, stage.discipline_for(issuable.project) || issuable.discipline) unless stage.project?
    has_required_role || user.is_admin? || user.is_app_owner? || user.is_project_admin_of?(issuable.project)
  end

  # Same matrix as Workflows::StagePolicy#new? - admin-only while the
  # transition's workflow is global, but a project-owned clone's own
  # data_controller/project_admin may manage its transitions freely once
  # cloned. record.from_stage must be set for this to resolve - a brand
  # new, totally blank Workflows::Transition has nowhere to read a
  # workflow from, so Workflows::TransitionsController#new builds one with
  # an unsaved (never persisted) from_stage carrying the right workflow,
  # purely so this has something to check against.
  def new?
    return false if user.nil?
    return true if user.is_admin? || user.is_app_owner?
    owner_project = record.from_stage&.workflow&.project
    return false if owner_project.nil?
    user.is_project_admin_of?(owner_project) || user.is_data_controller_of?(owner_project)
  end

  def create?
    new?
  end

  def edit?
    new?
  end

  def update?
    edit?
  end

  def destroy?
    edit?
  end
end
