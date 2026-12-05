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
class Workflows::TransitionPolicy < ApplicationPolicy
  # Reuses the exact role-scoping idiom
  # DisciplineResourcePolicy#user_is_accredited? already uses
  # (user.has_role?(role, record.discipline)), just resolving the
  # discipline from the stage when it pins one, rather than always from
  # the issuable.
  def perform?
    return false if user.nil?
    issuable, transition = record
    return false if issuable.nil? || transition.nil? || issuable.current_stage.nil?
    stage = transition.from_stage
    return false unless stage.id == issuable.current_stage_id
    discipline = stage.discipline || issuable.discipline
    user.has_role?(stage.required_role, discipline) ||
      user.is_admin? || user.is_app_owner?
  end
end
