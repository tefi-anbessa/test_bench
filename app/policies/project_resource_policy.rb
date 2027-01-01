# frozen_string_literal: true

# Base policy for resources that belong to a project and don't belong to a discipline.
# (Discipline, ChangeManagement::Request, etc.)
# These classes cannot use the record's discipline to define required role.
# The including test must define user_is_accredited(project).
# Class must belong to project for scope association.

# Scope to current project.
class ProjectResourcePolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      if current_project.present? && user_has_project_role?(current_project)
        scope.where(project_id: current_project.id)
      else
        scope.none
      end
    end
  end

  def index?
    # Protect against url injection
    return false if user.nil?
    user_has_project_role?(current_project)
  end

  def show?
    # Protect against url injection
    return false if user.nil?
    # user_has_project_role? already covers global roles - see its own comment.
    record.is_a?(ApplicationRecord) &&
      current_project.present? &&
      record.project == current_project &&
      user_has_project_role?(current_project)
  end

  def new?
    # Protect against url injection
    return false if user.nil?
    # Content modification actions require current project to be set
    # The controller will require current project to be set.
    user_is_accredited?(record) && record.project == current_project
  end

  def create?
    # Protect against url injection
    return false if user.nil?
    # Content modification actions require current project to be set
    # Including classes set the accreditation requirements.
    current_project.present? &&
      user_is_accredited?(record) &&
      record.project == current_project
  end

  # Spreadsheet import (see Importable/Import::Base). Unlike
  # DisciplineResourcePolicy#import?, there's no discipline involved at
  # all to be ambiguous about - a project-nested model's import is always
  # project-wide, so this is exactly new?'s own bar.
  def import?
    return false if user.nil?
    user_is_accredited?(record) && record.project == current_project
  end

  # Spreadsheet export (see ExportableResource). Read-only, and exports
  # only what the index already shows, so it's index?'s own bar.
  def export?
    index?
  end

  def edit?
    # Protect against url injection
    return false if user.nil?
    # Content modification actions require current project to be set
    # Including classes set the accreditation requirements.
    current_project.present? &&
      user_is_accredited?(record) &&
      record.project == current_project
  end

  def update?
    # Protect against url injection
    return false if user.nil?
    # Content modification actions require current project to be set
    # Including classes set the accreditation requirements.
    current_project.present? &&
      user_is_accredited?(record) &&
      record.project == current_project
  end

  def destroy?
    # Protect against url injection
    return false if user.nil?
    # Destroy does not require global admins to have current project
    return true if user.is_admin? || user.is_app_owner?
    current_project.present? &&
      user.is_project_admin_of?(current_project) &&
      record.project == current_project
  end

  # #copy's destination side: can the user create a copy of this type in
  # current_project right now - same bar as #new?.
  def copy?
    return false if user.nil?
    user_is_accredited?(record) && record.project == current_project
  end

  # #copy's source side - lets a user pull an existing record from ANY
  # project they hold a role on (not just current_project) as the
  # starting point for a new one, per docs/ROLES_AND_PERMISSIONS.md's
  # #copy convention. Deliberately does NOT require record.project ==
  # current_project - that's the one constraint this action exists to
  # cross. Reaching copy_from? at all says nothing about whether the
  # destination side is authorized - that's #copy? above, checked
  # separately once a specific record is picked to copy into
  # current_project.
  def copy_from?
    return false if user.nil?
    record.is_a?(ApplicationRecord) && user_has_project_role?(record.project)
  end

  private

    def user_is_accredited?(record)
      raise NotImplementedError, "#{self.class.name} must implement user_is_accredited?"
    end
end
