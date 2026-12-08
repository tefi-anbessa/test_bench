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

  # Creating a brand new *global* Workflow is global-admin-only - unlike
  # SourceFormat, the risk of an unreviewed workflow entering the shared
  # catalog is too high to let project roles contribute (see
  # docs/ROLES_AND_PERMISSIONS.md's Workflow and ComplianceStrategy
  # section). This never gates cloning - see #clone_to_project?/
  # #clone_to_project_for? below, which don't touch the shared catalog at
  # all and have their own, broader rule.
  def new?
    return false if user.nil?
    user.is_admin? || user.is_app_owner?
  end

  def create?
    new?
  end

  # Matrix: editing a *global* Workflow is Global-Admin-only (editing
  # shared, system-wide reference data is more tightly held than
  # contributing to it - same matrix as SourceFormatPolicy). A
  # project-owned clone is different - it's that project's own data, so
  # its own data_controller/project_admin may edit (and rename) it freely,
  # matching docs/ROLES_AND_PERMISSIONS.md's Workflow and ComplianceStrategy
  # section.
  def edit?
    return false if user.nil?
    user.is_admin? || user.is_app_owner? || owns_this_clone?
  end

  def update?
    edit?
  end

  def destroy?
    edit?
  end

  # A coarse gate - "is this user ever allowed to clone, for at least one
  # project" - used only to decide whether to offer the clone UI at all
  # (WorkflowsController#show) and as the plain `authorize @workflow`
  # check before the target project is even known. The real,
  # project-specific check is #clone_to_project_for?, called once the
  # target project is resolved (see WorkflowsController#clone_to_project) -
  # mirrors how Workflows::TransitionPolicy#perform? needs more context
  # than a single record can carry.
  def clone_to_project?
    return false if user.nil?
    user.is_admin? || user.is_app_owner? ||
      user.roles.exists?(name: :project_admin) || user.roles.exists?(name: :data_controller)
  end

  # record is [workflow, project] here - see #clone_to_project? above.
  # Cloning doesn't touch the shared catalog at all, it only creates a
  # new row owned by the target project, so this is that project's own
  # data_controller/project_admin, not a global-admin-only check.
  def clone_to_project_for?
    return false if user.nil?
    _workflow, project = record
    return false if project.nil?
    user.is_admin? || user.is_app_owner? ||
      user.is_project_admin_of?(project) || user.is_data_controller_of?(project)
  end

  private

    # A project-owned clone is edited/renamed by its own project's
    # data_controller/project_admin, never by anyone else's - a global
    # (project-less) Workflow has no "own project" to check, so this is
    # always false for one.
    def owns_this_clone?
      return false if record.project.nil?
      user.is_project_admin_of?(record.project) || user.is_data_controller_of?(record.project)
    end
end
