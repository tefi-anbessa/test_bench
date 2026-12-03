# frozen_string_literal: true

# Authorizes firing a specific WorkflowTransition on a specific issuable -
# a narrower, additional check alongside whatever document/record-level
# policy already gates ordinary access (e.g. IssuePolicy/DocumentPolicy).
# The required role genuinely depends on *which* transition, not just
# which model, so this is checked against a [issuable, transition] pair
# rather than a single record - Pundit's `[a, b]` array convenience is for
# namespacing (`[:admin, post]` -> `Admin::PostPolicy`), not for combining
# two unrelated records, so callers use the existing
# `policy_for(record, policy_class)` helper (ApplicationController) rather
# than the raising `authorize` helper, which would otherwise hand Pundit's
# NotAuthorizedError the array itself as `record` - see
# IssuesController#perform_transition for why that matters:
#
#   policy_for([@issue, @transition], WorkflowTransitionPolicy).perform?
class WorkflowTransitionPolicy < ApplicationPolicy
  # Reuses the exact role-scoping idiom
  # DisciplineResourcePolicy#user_is_accredited? already uses
  # (user.has_role?(role, record.discipline)), just parameterized
  # per-transition instead of fixed per-class.
  def perform?
    return false if user.nil?
    issuable, transition = record
    return false if issuable.nil? || transition.nil? || issuable.current_stage.nil?
    return false unless transition.from_stage_id == issuable.current_stage_id
    user.has_role?(transition.required_role, issuable.discipline) ||
      user.is_admin? || user.is_app_owner?
  end
end
