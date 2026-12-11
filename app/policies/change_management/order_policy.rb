# frozen_string_literal: true
module ChangeManagement
  class OrderPolicy < ProjectResourcePolicy
    # Returns the resource record
    def order
      record
    end

    # Same shape as ProposalPolicy - only a project_manager or admin may
    # initiate an Order; the lead discipline's own designer may edit it
    # once it exists, but never initiate it.
    def new?
      return false if user.nil?
      user_can_initiate? && record.project == current_project
    end

    def create?
      return false if user.nil?
      current_project.present? && user_can_initiate? && record.project == current_project
    end

    # Inherit Scope from ProjectResourcePolicy

    # Inherit edit?/update?/destroy? from ProjectResourcePolicy.

    private

      # is_project_manager_of?/is_project_admin_of? are Rolify's own
      # dynamically-generated shortcuts for has_role?(:project_manager/
      # :project_admin, resource) - see ProposalPolicy's own comment.
      #
      # project_admin is treated as elevated within their own project
      # throughout ProjectResourcePolicy (e.g. the inherited destroy?,
      # unmodified) even though the RBAC matrix has no separate "Project
      # Admin" column - same precedent extended here, mirroring
      # ProposalPolicy.
      def user_can_initiate?
        user.is_project_manager_of?(record.project) ||
          user.is_project_admin_of?(record.project) ||
          user.is_admin? || user.is_app_owner?
      end

      # record.discipline resolves through Order#discipline's own
      # delegation to its proposal.
      def user_is_accredited?(record)
        return false if user.nil?
        user.is_project_manager_of?(record.project) ||
          user.has_role?(:designer, record.discipline) ||
          user.is_project_admin_of?(record.project) ||
          user.is_admin? || user.is_app_owner?
      end
  end
end
