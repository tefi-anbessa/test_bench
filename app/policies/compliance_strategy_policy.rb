# frozen_string_literal: true

class ComplianceStrategyPolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.all
    end
  end

  def index?
    return false if user.nil?
    true
  end

  def show?
    return false if user.nil?
    true
  end

  # Global-admin-only, with no clone exception at all - unlike Workflow,
  # ComplianceStrategy is never project-owned (see
  # docs/ROLES_AND_PERMISSIONS.md's Workflow and ComplianceStrategy
  # section), so project roles have no path to creating one.
  def new?
    return false if user.nil?
    user.is_admin? || user.is_app_owner?
  end

  def create?
    new?
  end

  # Matrix: Edit ComplianceStrategy is Global-Admin-only (same reasoning
  # as SourceFormatPolicy/WorkflowPolicy), with the additional "locked
  # after first use" rule - once anything references this strategy, it's
  # not safe to edit in place even for an admin.
  def edit?
    return false if user.nil?
    return false if record.locked_for_editing?
    user.is_admin? || user.is_app_owner?
  end

  def update?
    edit?
  end

  def destroy?
    return false if user.nil?
    return false if record.locked_for_editing?
    user.is_admin? || user.is_app_owner?
  end
end
