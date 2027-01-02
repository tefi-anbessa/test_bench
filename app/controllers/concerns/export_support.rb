# Private helpers shared by every controller action that sends an
# Export::Spreadsheet download - ExportableResource's index export, and
# the document and Issue snapshot exports.
module ExportSupport
  extend ActiveSupport::Concern

  private

  # The group_by param, checked against model_class.export_group_by_keys;
  # nil when none was asked for.
  def export_group_by(model_class)
    group_by = params[:group_by].presence
    return nil if group_by.nil?
    raise ApplicationController::ConflictError, :invalid_param unless group_by.in?(model_class.export_group_by_keys)
    group_by
  end

  # The summary rows that end every export's summary sheet.
  def export_summary_footer(model_class, count, group_by)
    [
      ([I18n.t("exports.summary.grouped_by"), model_class.human_attribute_name(group_by)] if group_by),
      [I18n.t("exports.summary.records"), count],
      [I18n.t("exports.summary.exported_by"), current_user.label],
      [I18n.t("exports.summary.exported_at"), I18n.l(Time.zone.now, format: :long)],
      [I18n.t("exports.summary.locale"), I18n.locale.to_s]
    ].compact
  end

  # The file name part that marks a grouped export; nil when not grouped.
  def export_group_by_filename_part(model_class, group_by)
    I18n.t("exports.filename.grouped_by", column: model_class.human_attribute_name(group_by)) if group_by
  end

  # The non-nil parts joined with "_". Anything but letters, marks, digits
  # and hyphens becomes "_" - a project's label separator can be ":" or
  # "/", which aren't safe in a file name.
  def export_filename_from(parts)
    "#{parts.compact.join('_').gsub(/[^\p{L}\p{M}\p{N}-]+/, '_')}.xlsx"
  end

  def send_export(model_class:, rows:, summary:, group_by:, filename:)
    workbook = Export::Spreadsheet.new(model_class: model_class, rows: rows, summary: summary, group_by: group_by)
    send_data workbook.to_xlsx, filename: filename, type: :xlsx, disposition: :attachment
  end
end
