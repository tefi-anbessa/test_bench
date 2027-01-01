# Spreadsheet exports (see ExportableResource) are served as .xlsx.
Mime::Type.register "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", :xlsx
