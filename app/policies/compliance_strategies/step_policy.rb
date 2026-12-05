# frozen_string_literal: true

# A step is managed inline on its ComplianceStrategy's own show page (no
# index/show of its own) - this gates new/create/edit/update/destroy only,
# deferring the "locked after first use" rule to the parent strategy
# itself (a step is never referenced independently of its strategy - see
# ComplianceStrategy#locked_for_editing?).
class ComplianceStrategies::StepPolicy < ApplicationPolicy
  # No real restriction - a step isn't independently browsable (see class
  # comment), but policy_scope still needs a Scope defined to resolve a
  # single record by id in ComplianceStrategies::StepsController#set_step.
  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.all
    end
  end

  def new?
    return false if user.nil?
    return false if record.compliance_strategy.locked_for_editing?
    user.is_admin? || user.is_app_owner? || user.roles.exists?(name: :project_admin) ||
      user.roles.exists?(name: ComplianceStrategy.required_role)
  end

  def create?
    new?
  end

  def edit?
    return false if user.nil?
    return false if record.compliance_strategy.locked_for_editing?
    user.is_admin? || user.is_app_owner?
  end

  def update?
    edit?
  end

  def destroy?
    edit?
  end
end
