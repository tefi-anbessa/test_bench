# app/services/export/spreadsheet.rb
module Export
  # Builds an .xlsx workbook from Exportable#export_row hashes - a live
  # export's rows or a DataSnapshot's stored ones, which have the same
  # shape. Written in the current locale: headings are the model's
  # translated attribute names and enum values their translated labels.
  # Other values are written raw, so the sheet can calculate with them. The
  # "id" key is left out - import matches on natural keys, not database ids.
  #
  # The data sheet comes first, with its headings in row 1, because that's
  # the sheet and row an import reads by default - an exported sheet can be
  # imported back. A last sheet lists what produced the export (summary).
  class Spreadsheet
    SHEET_NAME_LIMIT = 31
    # Characters Excel doesn't allow in a sheet name.
    SHEET_NAME_FORBIDDEN = %r{[\[\]:*?/\\]}

    # rows: Exportable#export_row hashes, all from model_class.
    # summary: [label, value] pairs for the summary sheet.
    def initialize(model_class:, rows:, summary:)
      @model_class = model_class
      @rows = rows
      @summary = summary
    end

    def to_xlsx
      package = Axlsx::Package.new
      workbook = package.workbook
      heading_style = workbook.styles.add_style(b: true)
      sheet_names = []

      add_sheet(workbook, sheet_names, model_class.model_name.human(count: 2)) do |sheet|
        if keys.any?
          sheet.add_row(keys.map { |key| model_class.human_attribute_name(key) }, style: heading_style)
          rows.each { |row| add_values(sheet, keys.map { |key| cell_value(key, row[key]) }) }
        end
      end

      add_sheet(workbook, sheet_names, I18n.t("exports.summary.sheet")) do |sheet|
        summary.each { |label, value| add_values(sheet, [label, value], style: [heading_style, nil]) }
      end

      package.to_stream.read
    end

    private

    attr_reader :model_class, :rows, :summary

    # Every key any row has, in first-seen order - a snapshot's older rows
    # can lack a key added to export_row since.
    def keys
      @keys ||= rows.flat_map(&:keys).uniq - ["id"]
    end

    def cell_value(key, value)
      return value unless model_class.defined_enums.key?(key) && !value.nil?
      model_class.enum_label(key, value)
    end

    # Strings are typed as strings, so a value like "0012" keeps its zeros
    # instead of becoming a number, and formulas are escaped, so a value
    # starting with "=" is shown, not run.
    def add_values(sheet, values, style: nil)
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
