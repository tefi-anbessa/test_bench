require "test_helper"

module Export
  class SpreadsheetTest < ActiveSupport::TestCase
    setup do
      @project = create(:project)
      @electrical = @project.disciplines.find_by!(name: "Electrical")
      @summary = [["Label", "Value"]]
    end

    def motor(location: nil, **attributes)
      tag = create(:tag, :unique_tag, discipline: @electrical, prefix: "MTR", suffix: "", tagable_type: "Electrical::Motor",
        location: location)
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

    def export(rows, model_class: Electrical::Motor, summary: @summary, group_by: nil)
      Spreadsheet.new(model_class: model_class, rows: rows, summary: summary, group_by: group_by).to_xlsx
    end

    test "the data sheet comes first, with translated headings and enum labels, and no id" do
      record = motor(motor_type: :induction)
      sheets = I18n.with_locale(:km) { read(export([record.export_row])) }

      name, rows = sheets.first
      assert_equal I18n.with_locale(:km) { Electrical::Motor.model_name.human(count: 2) }, name
      headings = rows.first
      expected = I18n.with_locale(:km) { (record.export_row.keys - ["id"]).map { |key| Electrical::Motor.human_attribute_name(key) } }
      assert_equal expected, headings
      motor_type = headings.index(I18n.with_locale(:km) { Electrical::Motor.human_attribute_name(:motor_type) })
      assert_equal I18n.with_locale(:km) { Electrical::Motor.enum_label(:motor_type, "induction") }, rows.second[motor_type]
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

    test "a polymorphic association is headed by its name then its label, with the type as a translated model name" do
      row = { "id" => 1, "tag" => "W-0001", "from_type" => "Electrical::Circuit", "from" => "AB-E-DB-0001-#01",
              "to_type" => "Electrical::Demand", "to" => "AB-E-MTR-0001" }
      rows = I18n.with_locale(:km) { read(export([row], model_class: Cable)) }.values.first

      I18n.with_locale(:km) do
        label = I18n.t("show.label")
        expected_headings = [Cable.human_attribute_name(:tag), Cable.human_attribute_name(:from),
          I18n.t("exports.association_label", association: Cable.human_attribute_name(:from), label: label),
          Cable.human_attribute_name(:to),
          I18n.t("exports.association_label", association: Cable.human_attribute_name(:to), label: label)]
        assert_equal expected_headings, rows.first
        assert_equal [Electrical::Circuit.model_name.human, "AB-E-DB-0001-#01", Electrical::Demand.model_name.human, "AB-E-MTR-0001"],
          rows.second[1..4]
      end
    end

    test "a hash or array value is written as JSON" do
      row = { "id" => 1, "tag" => "A", "notes" => { "a" => 1 }, "items" => [1, 2] }
      assert_equal ["A", '{"a":1}', "[1,2]"], read(export([row])).values.first.second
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

    test "grouped, there's a sheet per value in name order, then one for rows with no value, all with the same columns" do
      pump_room = create(:location, project: @project, name: "Pump Room")
      annex = create(:location, project: @project, name: "Annex")
      records = [motor(location: pump_room), motor(location: annex), motor(location: pump_room), motor]
      sheets = read(export(records.map(&:export_row), group_by: "location"))

      assert_equal ["Annex", "Pump Room", I18n.t("exports.no_value"), I18n.t("exports.summary.sheet")], sheets.keys
      data = sheets.values.first(3)
      assert_equal [1, 2, 1], data.map { |rows| rows.size - 1 }
      assert_equal 1, data.map(&:first).uniq.size
      location_column = data.first.first.index(Electrical::Motor.human_attribute_name(:location))
      assert_equal ["Pump Room", "Pump Room"], data.second.drop(1).map { |row| row[location_column] }
    end

    test "grouped by an enum, sheets are named by the enum's label" do
      records = [motor(motor_type: :dc), motor(motor_type: :induction)]
      sheets = read(export(records.map(&:export_row), group_by: "motor_type"))
      expected = %w[dc induction].map { |key| Electrical::Motor.enum_label(:motor_type, key) }.sort
      assert_equal expected, sheets.keys.first(2)
    end

    test "grouped by stage, sheets are in numeric order" do
      records = [10, 2, 0].map { |stage| motor.tap { |record| record.tag.update!(stage: stage) } }
      sheets = read(export(records.map(&:export_row), group_by: "stage"))
      assert_equal ["0", "2", "10", I18n.t("exports.summary.sheet")], sheets.keys
    end

    test "grouped with no rows gives the one model sheet" do
      sheets = read(export([], group_by: "location"))
      assert_equal Electrical::Motor.model_name.human(count: 2), sheets.keys.first
      assert_equal 2, sheets.size
    end

    test "sheet names are cleaned, cut to Excel's limit and made unique" do
      spreadsheet = Spreadsheet.new(model_class: Electrical::Motor, rows: [], summary: [])
      assert_equal "a b c", spreadsheet.send(:sheet_name, "a:b/c", [])
      long = "x" * 40
      assert_equal "x" * 31, spreadsheet.send(:sheet_name, long, [])
      assert_equal "#{'x' * 27} (2)", spreadsheet.send(:sheet_name, long, ["X" * 31])
    end

    test "an export imports back, in the language it was exported in" do
      pump_room = create(:location, project: @project, name: "Pump Room")
      source = [motor(motor_type: :synchronous, poles: 6, notes: "Pump drive", location: pump_room), motor(motor_type: :dc, poles: 2)]
      source.first.tag.update!(stage: 3)
      xlsx = I18n.with_locale(:th) { export(source.map(&:export_row)) }

      other_electrical = create(:project).disciplines.find_by!(name: "Electrical")
      target_pump_room = create(:location, project: other_electrical.project, name: "Pump Room")
      targets = source.map do |record|
        create(:tag, discipline: other_electrical, prefix: record.tag.prefix, serial: record.tag.serial, suffix: "",
          tagable_type: "Electrical::Motor", location: nil)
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

      Import::Committer.new(importer: importer, rows: rows, partial: false).call
      assert_equal [target_pump_room, nil], targets.map { |tag| tag.reload.location }
      assert_equal [3, 0], targets.map(&:stage)
    end
  end
end
