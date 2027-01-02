# app/services/export/spreadsheet.rb
module Export
  # Builds an .xlsx workbook from Exportable#export_row hashes - a live
  # export's rows or a DataSnapshot's stored ones, which have the same
  # shape. Written in the current locale: headings come from the model's
  # Exportable.export_heading, enum values are their translated labels, and
  # a polymorphic association's class name is its translated model name.
  # Other values are written raw, so the sheet can calculate with them. The
  # "id" key is left out - import matches on natural keys, not database ids.
  #
  # The data comes first, with headings in row 1 of each sheet, because
  # that's the sheet and row an import reads by default - an exported sheet
  # can be imported back. Grouped (group_by), there's one data sheet per
  # value of that key, named by the value, with rows lacking a value on a
  # sheet of their own; ungrouped, one sheet named by the model. Every data
  # sheet has the same columns, the group's included. A last sheet lists
  # what produced the export (summary).
  class Spreadsheet
    SHEET_NAME_LIMIT = 31
    # Characters Excel doesn't allow in a sheet name.
    SHEET_NAME_FORBIDDEN = %r{[\[\]:*?/\\]}

    # rows: Exportable#export_row hashes, all from model_class.
    # summary: [label, value] pairs for the summary sheet.
    # group_by: an export_row key, or nil for one data sheet.
    def initialize(model_class:, rows:, summary:, group_by: nil)
      @model_class = model_class
      @rows = rows
      @summary = summary
      @group_by = group_by
    end

    def to_xlsx
      package = Axlsx::Package.new
      workbook = package.workbook
      heading_style = workbook.styles.add_style(b: true)
      sheet_names = []

      data_sheets.each do |name, sheet_rows|
        add_sheet(workbook, sheet_names, name) do |sheet|
          next if keys.empty?
          sheet.add_row(keys.map { |key| model_class.export_heading(key) }, style: heading_style)
          sheet_rows.each { |row| add_values(sheet, keys.map { |key| cell_value(key, row[key]) }) }
        end
      end

      add_sheet(workbook, sheet_names, I18n.t("exports.summary.sheet")) do |sheet|
        summary.each { |label, value| add_values(sheet, [label, value], style: [heading_style, nil]) }
      end

      package.to_stream.read
    end

    private

    attr_reader :model_class, :rows, :summary, :group_by

    # [sheet name, rows] pairs. Groups are in numeric order for a numeric
    # column and in the order of their names otherwise, with the no-value
    # group last. A sheet is named by the value as its cells show it, or by
    # the stored value for a key in the model's export_sheet_name_raw_keys.
    def data_sheets
      return [[model_class.model_name.human(count: 2), rows]] if group_by.nil? || rows.empty?

      groups = rows.group_by { |row| row[group_by].presence }
      raw = group_by.in?(model_class.export_sheet_name_raw_keys)
      named = groups.except(nil).map do |value, group_rows|
        [(raw ? value : cell_value(group_by, value)).to_s, group_rows, value]
      end
      named.sort_by! { |name, _, value| value.is_a?(Numeric) ? value : name }
      named.map! { |name, group_rows, _| [name, group_rows] }
      named << [I18n.t("exports.no_value"), groups[nil]] if groups.key?(nil)
      named
    end

    # Every key any row has, in first-seen order - a snapshot's older rows
    # can lack a key added to export_row since.
    def keys
      @keys ||= rows.flat_map(&:keys).uniq - ["id"]
    end

    def cell_value(key, value)
      return value if value.nil?
      if model_class.defined_enums.key?(key)
        model_class.enum_label(key, value)
      elsif model_class.export_polymorphic_type_key?(key)
        value.to_s.safe_constantize&.model_name&.human || value
      else
        value
      end
    end

    # Strings are typed as strings, so a value like "0012" keeps its zeros
    # instead of becoming a number, and formulas are escaped, so a value
    # starting with "=" is shown, not run. A hash or array (a jsonb column)
    # is written as JSON text.
    def add_values(sheet, values, style: nil)
      values = values.map { |value| value.is_a?(Hash) || value.is_a?(Array) ? value.to_json : value }
      types = values.map { |value| value.is_a?(String) ? :string : nil }
      sheet.add_row(values, types: types, style: style, escape_formulas: true)
    end

    def add_sheet(workbook, taken, name, &)
      name = sheet_name(name, taken)
      taken << name
      workbook.add_worksheet(name: name, &)
    end

    # A name Excel accepts: forbidden characters replaced, cut to the
    # limit, and made unique (ignoring case) among the names already taken
    # by adding " (2)", " (3)" and so on.
    def sheet_name(name, taken)
      base = name.to_s.gsub(SHEET_NAME_FORBIDDEN, " ").squish
      candidate = base[0, SHEET_NAME_LIMIT]
      counter = 1
      while taken.any? { |existing| existing.casecmp?(candidate) }
        counter += 1
        suffix = " (#{counter})"
        candidate = base[0, SHEET_NAME_LIMIT - suffix.length] + suffix
      end
      candidate
    end
  end
end
