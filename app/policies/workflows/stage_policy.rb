# frozen_string_literal: true

# A stage is managed inline on its Workflow's own show page (no index/show
# of its own) - this gates new/create/edit/update/destroy only, with the
# same matrix WorkflowPolicy itself uses.
class Workflows::StagePolicy < ApplicationPolicy
  # No real restriction - a stage isn't independently browsable (see
  # class comment), but policy_scope still needs a Scope defined to
  # resolve a single record by id in Workflows::StagesController#set_stage.
  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.all
    end
  end

  # Same matrix as WorkflowPolicy#edit? - adding/editing/deleting a stage
  # is a catalog change while the stage's workflow is global (admin-only),
  # but once that workflow has been cloned, it's that project's own data,
  # so its own data_controller/project_admin may manage its stages freely.
  def new?
    return false if user.nil?
    return true if user.is_admin? || user.is_app_owner?
    owner_project = record.workflow.project
    return false if owner_project.nil?
    user.is_project_admin_of?(owner_project) || user.is_data_controller_of?(owner_project)
  end

  def create?
    new?
  end

  def edit?
    new?
  end

  def update?
    edit?
  end

  def destroy?
    edit?
  end
end
