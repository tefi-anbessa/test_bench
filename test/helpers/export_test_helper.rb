# frozen_string_literal: true

# Reads back a spreadsheet export download in a controller test.
module ExportTestHelper
  # The download's sheets as { name => rows }, read back with roo.
  def exported_sheets
    file = Tempfile.new(["export", ".xlsx"], binmode: true)
    file.write(response.body)
    file.flush
    workbook = Roo::Excelx.new(file.path)
    workbook.sheets.to_h { |name| [name, workbook.sheet(name).first_row ? workbook.sheet(name).to_a : []] }
  ensure
    file&.close!
  end

  # The first column of the first data sheet, below its headings.
  def exported_first_column
    exported_sheets.values.first.drop(1).map(&:first)
  end

  def exported_summary
    exported_sheets.values.last.to_h
  end

  def exported_filename
    response.headers["Content-Disposition"][/filename="([^"]+)"/, 1]
  end
end
