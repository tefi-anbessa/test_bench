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

  def new?
    return false if user.nil?
    user.is_admin? || user.is_app_owner? || user.roles.exists?(name: :project_admin) ||
      user.roles.exists?(name: ComplianceStrategy.required_role)
  end

  def create?
    return false if user.nil?
    user.is_admin? || user.is_app_owner? || user.roles.exists?(name: :project_admin) ||
      user.roles.exists?(name: ComplianceStrategy.required_role)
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
