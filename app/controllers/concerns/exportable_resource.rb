# Mixed into a model's own controller (see TagablesController) to add a
# spreadsheet-export download as one action, `export`, the counterpart of
# Importable's `import`. Named ExportableResource because the model
# concern that provides each row (Exportable#export_row) already has the
# name Exportable.
#
# The host controller's own before_actions set @discipline and/or
# @project, and the host supplies the records (with the index's current
# search applied), the model class and the authorization check. The
# workbook itself is Export::Spreadsheet's job.
module ExportableResource
  extend ActiveSupport::Concern
  include ExportSupport

  # GET .xlsx - the records the index currently shows, as a download. An
  # optional group_by param, one of the model's export_group_by_keys, gives
  # one sheet per value of that column.
  def export
    authorize_export!
    group_by = export_group_by(export_model_class)
    rows = export_records.map(&:export_row)
    filters = Export::FilterDescription.new(export_model_class, export_search_params).lines
    send_export(model_class: export_model_class, rows: rows, summary: export_summary(rows.size, filters, group_by),
      group_by: group_by, filename: export_filename(filtered: filters.any?, group_by: group_by))
  end

  private

  # === Host controller interface - required ===

  def export_model_class
    raise NotImplementedError, "#{self.class} must define #export_model_class"
  end

  # The records to export - the index's own scope with its current search
  # applied, without pagination.
  def export_records
    raise NotImplementedError, "#{self.class} must define #export_records"
  end

  def authorize_export!
    raise NotImplementedError, "#{self.class} must define #authorize_export!"
  end

  # === Host controller interface - optional ===

  # The search params as the index's search form sent them - described on
  # the summary sheet.
  def export_search_params
    params[:q]&.to_unsafe_h
  end

  # A [heading, value] pair naming the record the index is narrowed to
  # beyond its project and discipline (e.g. one switchboard's circuits),
  # recorded on the summary sheet and in the file name; nil when there's
  # none.
  def export_context
    nil
  end

  # === Shared ===

  def export_project
    @project || @discipline&.project
  end

  def export_summary(count, filters, group_by)
    [
      [Project.model_name.human, export_project.label],
      ([Discipline.model_name.human, @discipline.label] if @discipline),
      export_context,
      [I18n.t("exports.summary.model"), export_model_class.model_name.human(count: 2)],
      [I18n.t("exports.summary.filter"), filters.any? ? filters.join("\n") : I18n.t("exports.summary.no_filter")],
    ].compact + export_summary_footer(export_model_class, count, group_by)
  end

  # Project code, discipline code, any context, model and date, marked when
  # filtered or grouped so such a file can't be mistaken for a plain one by
  # its name.
  def export_filename(filtered:, group_by:)
    export_filename_from([
      export_project.code,
      @discipline&.code,
      export_context&.last,
      export_model_class.model_name.human(count: 2),
      export_group_by_filename_part(export_model_class, group_by),
      (I18n.t("exports.filename.filtered") if filtered),
      Time.zone.today.iso8601
    ])
  end
end
