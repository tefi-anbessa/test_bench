# frozen_string_literal: true

class WorkflowPolicy < ApplicationPolicy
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
      user.roles.exists?(name: Workflow.required_role)
  end

  def create?
    return false if user.nil?
    user.is_admin? || user.is_app_owner? || user.roles.exists?(name: :project_admin) ||
      user.roles.exists?(name: Workflow.required_role)
  end

  # Matrix: Edit Workflow is Global-Admin-only (unlike Create, which also
  # allows project_admin/data_controller - editing shared, system-wide
  # reference data is more tightly held than contributing to it). Same
  # matrix as SourceFormatPolicy.
  def edit?
    return false if user.nil?
    user.is_admin? || user.is_app_owner?
  end

  def update?
    return false if user.nil?
    user.is_admin? || user.is_app_owner?
  end

  def destroy?
    return false if user.nil?
    user.is_admin? || user.is_app_owner?
  end

  # Cloning doesn't touch the shared catalog at all - it only creates a
  # new, project-owned row - so it uses create?'s broader gate (a project's
  # own data_controller/project_admin can customize their project without
  # needing a global admin), not edit?'s admin-only one.
  def clone_to_project?
    create?
  end
end
