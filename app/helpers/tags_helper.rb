module TagsHelper
  # The serial as the tag forms show it, zero-padded to the project's
  # tag_serial_digits.
  def tag_serial_field_value(tag, discipline)
    tag.serial.to_s.rjust(discipline.project.tag_serial_digits, "0")
  end
end
