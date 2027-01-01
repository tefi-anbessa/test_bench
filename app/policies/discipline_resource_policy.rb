# frozen_string_literal: true

# Base policy for resources that belong to a discipline (Tag, Document, etc.)
# Class must delegate or implement project method.
# Tagable resources have no policy of their own - every pundit call for one
# goes through this policy via its tag (TagPolicy < DisciplineResourcePolicy,
# see app/policies/tag_policy.rb), never a per-model policy.

# Scope to current project
class DisciplineResourcePolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      if current_project.present? && user_has_project_role?(current_project)
        scope.where(discipline_id: Discipline.where(project_id: current_project.id))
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
    # Discipline nested resources must call new? with an instance object belonging to discipline,
    # not a class.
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
    # The controller will require current project to be set.
    user_is_accredited?(record) && record.project == current_project
  end

  def edit?
    # Protect against url injection
    return false if user.nil?
    # Content modification actions require current project to be set
    # The controller will require current project to be set.
    user_is_accredited?(record) && record.project == current_project
  end

  def update?
    # Protect against url injection
    return false if user.nil?
    # Content modification actions require current project to be set
    # The controller will require current project to be set.
    user_is_accredited?(record) && record.project == current_project
  end

  # Spreadsheet import (see Importable/Import::Base). A discipline-scoped
  # import already knows its discipline, so it's checked exactly like new?/
  # create? there. A project-wide import has no single discipline yet - it
  # can span several - so, called with the class itself, this instead asks
  # "is the user accredited on *any* discipline in this project", reusing
  # user_is_accredited? itself (rather than a separately-written check) so a
  # subclass's own override of it (e.g. DocTypePolicy, which checks a
  # :data_controller grant at either project or discipline level, not just
  # the record's own class) is honoured here too, not bypassed. Real
  # per-discipline authorization
  # still happens once a project-wide file's rows (and therefore which
  # disciplines are actually involved) are resolved - see
  # Import::Base#dry_run_rows.
  def import?
    return false if user.nil?
    accredited_in_current_project?
  end

  # Spreadsheet export (see ExportableResource). Read-only, and exports
  # only what the index already shows, so it's index?'s own bar.
  def export?
    index?
  end

  # #copy's destination side: can the user create a copy of this type in
  # current_project right now. Same question #import? asks, so it shares
  # the same check - see #accredited_in_current_project?. The source side
  # (is this specific record even available to copy from) is #copy_from?
  # below.
  def copy?
    return false if user.nil?
    accredited_in_current_project?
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

  def destroy?
    # Protect against url injection
    return false if user.nil?
    user&.is_admin? || 
    user&.is_app_owner? || 
    (user&.is_project_admin_of?(record.project) && record.project == current_project)
  end

  private

    # Shared by #import? and #copy? - both ask the same destination-side
    # question: can the user create a record of this type in
    # current_project right now. Works whether called with a specific
    # (possibly unsaved) instance, or with the bare class when no
    # discipline has been chosen yet (e.g. a project-wide entry point) -
    # in the latter case, true if accredited on *any* discipline in
    # current_project, reusing user_is_accredited? itself so a
    # subclass's own override of it (e.g. DocTypePolicy) is honoured
    # here too, not bypassed.
    def accredited_in_current_project?
      if record.is_a?(ApplicationRecord)
        user_is_accredited?(record) && record.project == current_project
      else
        return false if current_project.nil?
        return true if user.is_admin? || user.is_app_owner?
        Discipline.where(project_id: current_project.id).any? { |discipline| user_is_accredited?(record.new(discipline: discipline)) }
      end
    end

    # This method returns true when the user has permission for content modification actions.
    # record must respond to :discipline method
    def user_is_accredited?(record)
      # Ensure record is an instance, not a class.
      # The rails error is only for development transition phase.
      unless record.is_a?(ApplicationRecord)
        unless Rails.env.production?
          raise "Policy Error: #{record.class} called with class instead of instance. " \
                "Use an instance variable with discipline association."
        end
        return false
      end
      rr = record.class.required_role
      user.has_role?(rr, record.discipline) ||
        user.is_admin? || 
        user.is_app_owner? ||
        user.is_project_admin_of?(record.project)
    end
end
