# frozen_string_literal: true
module ChangeManagement
  class ProposalPolicy < ProjectResourcePolicy
    # Returns the resource record
    def proposal
      record
    end

    # Only a project_manager or admin may initiate a Proposal - never the
    # lead discipline's own designer (see
    # docs/ROLES_AND_PERMISSIONS.md's Change Management section). Unlike
    # RequestPolicy, create and edit accreditation genuinely differ here,
    # so new?/create? are overridden directly rather than relying on the
    # inherited ones, which both read from the same user_is_accredited?.
    def new?
      return false if user.nil?
      user_can_initiate? && record.project == current_project
    end

    def create?
      return false if user.nil?
      current_project.present? && user_can_initiate? && record.project == current_project
    end

    # Inherit Scope from ProjectResourcePolicy

    # Inherit edit?/update?/destroy? from ProjectResourcePolicy - edit?/
    # update? call user_is_accredited? below; destroy? is admin/
    # project-admin only, same as Request, no override needed.

    private

      # is_project_manager_of?/is_project_admin_of? are Rolify's own
      # dynamically-generated shortcuts (see lib/rolify/dynamic.rb) -
      # pure sugar for has_role?(:project_manager/:project_admin,
      # resource), nothing more. Used here for consistency with how the
      # rest of this codebase already spells these two particular checks
      # (DisciplinePolicy, ProjectPolicy) - :designer below has no such
      # established shortcut anywhere, so it stays as plain has_role?.
      #
      # project_admin is treated as elevated within their own project
      # throughout ProjectResourcePolicy (e.g. the inherited destroy?,
      # unmodified) even though the RBAC matrix has no separate "Project
      # Admin" column - same precedent extended here.
      def user_can_initiate?
        user.is_project_manager_of?(record.project) ||
          user.is_project_admin_of?(record.project) ||
          user.is_admin? || user.is_app_owner?
      end

      # A project_manager or the lead discipline's own designer may edit
      # once a Proposal exists (see docs/ROLES_AND_PERMISSIONS.md).
      def user_is_accredited?(record)
        return false if user.nil?
        user.is_project_manager_of?(record.project) ||
          user.has_role?(:designer, record.discipline) ||
          user.is_project_admin_of?(record.project) ||
          user.is_admin? || user.is_app_owner?
      end
  end
end
