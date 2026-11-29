class CableTypePolicy < DisciplineResourcePolicy
  def cable_type
    record
  end

  # Cable types are catalog/reference data, deliberately gated by a
  # narrower, dedicated role (CableType.required_role, :custodian) rather
  # than the discipline's generic design role - not open to every project
  # role like a typical discipline resource's index. custodian is only
  # ever granted at discipline level (unlike DocType's data_controller,
  # which can also be granted project-wide), so a discipline-scoped grant
  # only ever covers that one discipline's index, never the project-wide
  # one - this index? override exists for that index-visibility question,
  # not for role selection, which now comes straight from the model.
  # Called with the actual Discipline/Project being indexed (see
  # CableTypesController#index), not the bare class - that's what lets the
  # two cases be told apart at all.
  def index?
    return false if user.nil?
    case record
    when Discipline
      user.has_role?(CableType.required_role, record) ||
        user.is_project_admin_of?(record.project) ||
        user.is_admin? || user.is_app_owner?
    when Project
      user.is_project_admin_of?(record) ||
        user.is_admin? || user.is_app_owner?
    else
      false
    end
  end
end
