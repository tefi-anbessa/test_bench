# frozen_string_literal: true
  class LocationPolicy < ProjectResourcePolicy
    # Returns the resource record
    def location
      record
    end

    # Inherit Scope from ProjectResourcePolicy

    # Inherit all actions from ProjectResourcePolicy

    private

      # Location has a single required role (Location.required_role),
      # scoped to the project rather than a discipline - mirrors
      # DisciplineResourcePolicy#user_is_accredited?'s use of
      # record.class.required_role, just checked against record.project.
      def user_is_accredited?(record)
        # Ensure record is an instance, not a class.
        # The rails error is only for development transition phase.
        unless record.is_a?(ApplicationRecord)
          unless Rails.env.production?
            raise "Policy Error: #{record.class} called with class instead of instance. " \
                  "Use an instance variable with project association."
          end
          return false
        end
        user.has_role?(record.class.required_role, record.project) ||
          user.is_admin? ||
          user.is_app_owner? ||
          user.is_project_admin_of?(record.project)
      end
  end
