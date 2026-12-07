# frozen_string_literal: true

class IssuePolicy < DisciplineResourcePolicy
  # Returns the resource record
  def issue
    record
  end

  # Once an issue has reached a terminal stage, its content is final - see
  # Issue#workflow_complete?. Editing stays available for an issue with no
  # workflow at all (pre-feature data, or one never given a milestone).
  def edit?
    return false if user.nil?
    return false if record.workflow_complete?
    super
  end

  def update?
    edit?
  end

  # Setting or changing which Workflow this issue runs, overriding its
  # milestone's standard one, is a project-governance decision, not
  # ordinary content modification - gates the `workflow_id` form field and
  # param separately from edit?/update?. Scoped to the issue's own
  # project (unlike Workflow/ComplianceStrategy's own catalog policies,
  # which check the role broadly across every project, an Issue already
  # has one definite project to check against).
  def override_workflow?
    return false if user.nil?
    user.is_admin? || user.is_app_owner? ||
      user.is_project_admin_of?(record.project) ||
      user.is_data_controller_of?(record.project)
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      if current_project.present? && user_has_project_role?(current_project)
        scope.joins(document: { discipline: :project })
          .where(disciplines: { project_id: current_project.id })
      else
        scope.none
      end
    end
  end
end
