require "test_helper"

module Export
  class SpreadsheetTest < ActiveSupport::TestCase
    setup do
      @project = create(:project)
      @electrical = @project.disciplines.find_by!(name: "Electrical")
      @summary = [["Label", "Value"]]
    end

    def motor(**attributes)
      tag = create(:tag, :unique_tag, discipline: @electrical, prefix: "MTR", suffix: "", tagable_type: "Electrical::Motor")
      create(:electrical_motor, tag: tag, **attributes)
    end

    # The workbook's sheets as { name => rows }, read back with roo.
    def read(xlsx)
      file = Tempfile.new(["export", ".xlsx"], binmode: true)
      file.write(xlsx)
      file.flush
      workbook = Roo::Excelx.new(file.path)
      workbook.sheets.to_h do |name|
        sheet = workbook.sheet(name)
        [name, sheet.first_row ? sheet.to_a : []]
      end
    ensure
      file&.close!
    end

    def export(rows, model_class: Electrical::Motor, summary: @summary)
      Spreadsheet.new(model_class: model_class, rows: rows, summary: summary).to_xlsx
    end

    test "the data sheet comes first, with translated headings and enum labels, and no id" do
      record = motor(motor_type: :induction)
      sheets = I18n.with_locale(:km) { read(export([record.export_row])) }

      name, rows = sheets.first
      assert_equal I18n.with_locale(:km) { Electrical::Motor.model_name.human(count: 2) }, name
      headings = rows.first
      assert_equal I18n.with_locale(:km) { Electrical::Motor.human_attribute_name(:motor_type) }, headings[1]
      refute_includes headings, "id"
      assert_equal (record.export_row.keys - ["id"]).size, headings.size
      assert_equal I18n.with_locale(:km) { Electrical::Motor.enum_label(:motor_type, "induction") }, rows.second[1]
    end

    test "the summary sheet comes last" do
      sheets = read(export([motor.export_row], summary: [["Records", 1]]))
      assert_equal I18n.t("exports.summary.sheet"), sheets.keys.last
      assert_equal [["Records", 1]], sheets.values.last
    end

    test "strings stay strings and formulas aren't run" do
      row = { "id" => 1, "tag" => "0012", "notes" => "=1+1" }
      rows = read(export([row])).values.first
      assert_equal ["0012", "=1+1"], rows.second
    end

    test "rows lacking a later key still line up under their headings" do
      rows = read(export([{ "id" => 1, "tag" => "A" }, { "id" => 2, "tag" => "B", "notes" => "N" }])).values.first
      assert_equal [["A", nil], ["B", "N"]], rows.drop(1)
    end

    test "no rows gives a data sheet with no headings" do
      sheets = read(export([]))
      assert_equal 2, sheets.size
      assert_empty sheets.values.first
    end

    test "sheet names are cleaned, cut to Excel's limit and made unique" do
      spreadsheet = Spreadsheet.new(model_class: Electrical::Motor, rows: [], summary: [])
      assert_equal "a b c", spreadsheet.send(:sheet_name, "a:b/c", [])
      long = "x" * 40
      assert_equal "x" * 31, spreadsheet.send(:sheet_name, long, [])
      assert_equal "#{'x' * 27} (2)", spreadsheet.send(:sheet_name, long, ["X" * 31])
    end

    test "an export imports back, in the language it was exported in" do
      source = [motor(motor_type: :synchronous, poles: 6, notes: "Pump drive"), motor(motor_type: :dc, poles: 2)]
      xlsx = I18n.with_locale(:th) { export(source.map(&:export_row)) }

      other_electrical = create(:project).disciplines.find_by!(name: "Electrical")
      source.each do |record|
        create(:tag, discipline: other_electrical, prefix: record.tag.prefix, serial: record.tag.serial, suffix: "",
          tagable_type: "Electrical::Motor")
      end
      user = create(:user)
      user.grant(:designer, other_electrical)
      batch = create(:import_batch, user: user, project: other_electrical.project, discipline: other_electrical,
        importer_key: "electrical/motors", original_filename: "motors.xlsx", file_data: xlsx)
      importer = Import::Electrical::Motors.new(batch)
      batch.update!(column_mapping: importer.column_mapper.suggested_mapping.compact)

      rows = importer.dry_run_rows(pundit_user: ApplicationPolicy::UserContext.new(user, other_electrical.project))
      assert rows.all?(&:valid?), rows.flat_map(&:error_messages).join(", ")
      compared = %w[motor_type frame_size poles ingress_protection speed_rated notes]
      assert_equal source.map { |r| r.attributes.slice(*compared) }.sort_by(&:to_s),
        rows.map { |r| r.record.attributes.slice(*compared) }.sort_by(&:to_s)
    end
  end
end
