# Sends a :data_snapshot document's content as a spreadsheet download -
# either its current content (DocumentsController#export) or its content
# as of one Issue transition (IssuesController#export_snapshot). The
# document's content model gives the headings, enum labels and group-by
# keys.
module DocumentContentExport
  extend ActiveSupport::Concern
  include ExportSupport

  private

  # transition_event: nil for the current content; otherwise the rows are
  # that transition's content, and the summary and file name say which
  # issue and transition they came from.
  def send_document_export(document, rows, transition_event: nil)
    model_class = document.content_model_class
    group_by = export_group_by(model_class)
    issue = transition_event&.issuable
    content = if transition_event
      I18n.t("exports.summary.content_as_of", transition: transition_event.transition.display_name,
        date: I18n.l(transition_event.created_at, format: :long))
    else
      I18n.t("exports.summary.content_current")
    end
    summary = [
      [Project.model_name.human, document.project.label],
      [Discipline.model_name.human, document.discipline.label],
      [Document.model_name.human, document.doc_number],
      ([Issue.model_name.human, issue.revision_code] if issue),
      [I18n.t("exports.summary.content"), content],
      [I18n.t("exports.summary.model"), model_class.model_name.human(count: 2)]
    ].compact + export_summary_footer(model_class, rows.size, group_by)
    filename = export_filename_from([
      document.doc_number,
      issue&.revision_code,
      transition_event&.transition&.display_name,
      model_class.model_name.human(count: 2),
      export_group_by_filename_part(model_class, group_by),
      (transition_event&.created_at || Time.zone.now).to_date.iso8601
    ])
    send_export(model_class: model_class, rows: rows, summary: summary, group_by: group_by, filename: filename)
  end
end
