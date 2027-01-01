module ProjectsHelper
  # [text, value] pairs for a presentation setting's radio buttons, from the
  # values its validation allows - see Project.allowed_values.
  def project_setting_options(attribute)
    Project.allowed_values(attribute).map { |value| [project_setting_display(value), value] }
  end

  # A presentation setting as the show page displays it.
  def project_setting_text(project, attribute)
    project_setting_display(project.public_send(attribute))
  end

  # A separator is shown in quotes, with its spaces non-breaking so they
  # stay visible and aren't collapsed; an empty one shows as "None".
  # Numbers are shown as they are.
  def project_setting_display(value)
    return value.to_s unless value.is_a?(String)
    return t("form.none") if value.empty?

    "\"#{value.tr(' ', "\u00A0")}\""
  end
end
