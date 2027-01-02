require "test_helper"

# Starter tests for Import::Electrical::Heaters (see
# app/services/import/electrical/heaters.rb) - mirrors
# Import::Electrical::Motors' own hand-written tests structurally, per
# Import::Electrical::Motors' own comment.
class Electrical::HeatersTest < ActiveSupport::TestCase
  setup do
    @project = create(:project)
    @electrical = @project.disciplines.find_by!(name: "Electrical")
    @user = create(:user)
    @user.grant(:designer, @electrical)
    @pundit_user = ApplicationPolicy::UserContext.new(@user, @project)
  end

  def orphaned_tag(prefix: "HTR", serial: 1)
    create(:tag, :unique_tag, discipline: @electrical, prefix: prefix, serial: serial, suffix: "", tagable_type: "Electrical::Heater")
  end

  def build_batch(csv:, column_mapping:)
    create(:import_batch,
      user: @user, project: @project, discipline: @electrical,
      original_filename: "heaters.csv", file_data: csv, column_mapping: column_mapping)
  end

  def default_mapping
    { "Tag" => "full_tag", "Heater Type" => "heater_type", "Application" => "application" }
  end

  test "resolves an existing, unassigned, correctly-typed tag by bare full_tag" do
    tag = orphaned_tag
    csv = "Tag,Heater Type,Application\n#{tag.full_tag},immersion,drying\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Electrical::Heaters.new(batch).dry_run_rows(pundit_user: @pundit_user)

    assert_equal 1, rows.size
    assert rows.all?(&:valid?), rows.flat_map(&:error_messages).join(", ")
  end

  test "a spreadsheet-cased enum value still coerces to the correct enum key" do
    tag = orphaned_tag
    csv = "Tag,Heater Type,Application\n#{tag.full_tag},Immersion,Drying\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Electrical::Heaters.new(batch).dry_run_rows(pundit_user: @pundit_user)

    assert rows.all?(&:valid?), rows.flat_map(&:error_messages).join(", ")
    assert_equal "immersion", rows.first.record.heater_type
    assert_equal "drying", rows.first.record.application
  end

  test "tag not found is a hard per-row error" do
    csv = "Tag,Heater Type,Application\nNOPE9999,immersion,drying\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Electrical::Heaters.new(batch).dry_run_rows(pundit_user: @pundit_user)
    refute rows.first.valid?
    assert_includes rows.first.error_messages, I18n.t("import.tagable.tag_not_found", tag: "NOPE9999")
  end

  test "a tag already assigned to another tagable is a hard per-row error" do
    tag = orphaned_tag
    create(:electrical_heater, tag: tag)
    csv = "Tag,Heater Type,Application\n#{tag.full_tag},immersion,drying\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Electrical::Heaters.new(batch).dry_run_rows(pundit_user: @pundit_user)
    refute rows.first.valid?
    assert_includes rows.first.error_messages, I18n.t("import.tagable.tag_already_assigned", tag: tag.full_tag, model: Electrical::Heater.model_name.human)
  end

  test "authorize! rejects a user without a role on the resolved tag's discipline" do
    tag = orphaned_tag
    other_user = create(:user)
    other_pundit_user = ApplicationPolicy::UserContext.new(other_user, @project)
    csv = "Tag,Heater Type,Application\n#{tag.full_tag},immersion,drying\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    assert_raises(Pundit::NotAuthorizedError) { Import::Electrical::Heaters.new(batch).dry_run_rows(pundit_user: other_pundit_user) }
  end

  test "commit links the tagable to the resolved tag" do
    tag = orphaned_tag
    csv = "Tag,Heater Type,Application\n#{tag.full_tag},immersion,drying\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)
    importer = Import::Electrical::Heaters.new(batch)
    rows = importer.dry_run_rows(pundit_user: @pundit_user)

    Import::Committer.new(importer: importer, rows: rows, partial: false).call

    tag.reload
    assert_equal "Electrical::Heater", tag.tagable_type
    assert tag.tagable_id.present?
  end
end
