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

  def new?
    return false if user.nil?
    user.is_admin? || user.is_app_owner? || user.roles.exists?(name: :project_admin) ||
      user.roles.exists?(name: Workflow.required_role)
  end

  def create?
    new?
  end

  def edit?
    return false if user.nil?
    user.is_admin? || user.is_app_owner?
  end

  def update?
    edit?
  end

  def destroy?
    edit?
  end
end
