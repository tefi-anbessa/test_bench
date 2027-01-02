require "test_helper"

# Starter tests for Import::Electrical::LightCcts (see
# app/services/import/electrical/light_ccts.rb) - mirrors
# Import::Electrical::Motors' own hand-written tests structurally, per
# Import::Electrical::Motors' own comment.
class Electrical::LightCctsTest < ActiveSupport::TestCase
  setup do
    @project = create(:project)
    @electrical = @project.disciplines.find_by!(name: "Electrical")
    @user = create(:user)
    @user.grant(:designer, @electrical)
    @pundit_user = ApplicationPolicy::UserContext.new(@user, @project)
  end

  def orphaned_tag(prefix: "LGT", serial: 1)
    create(:tag, :unique_tag, discipline: @electrical, prefix: prefix, serial: serial, suffix: "", tagable_type: "Electrical::LightCct")
  end

  def build_batch(csv:, column_mapping:)
    create(:import_batch,
      user: @user, project: @project, discipline: @electrical,
      original_filename: "light_ccts.csv", file_data: csv, column_mapping: column_mapping)
  end

  def default_mapping
    { "Tag" => "full_tag", "Light Fitting Type" => "light_fitting_type", "Quantity" => "quantity" }
  end

  test "resolves an existing, unassigned, correctly-typed tag by bare full_tag" do
    tag = orphaned_tag
    csv = "Tag,Light Fitting Type,Quantity\n#{tag.full_tag},general,4\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Electrical::LightCcts.new(batch).dry_run_rows(pundit_user: @pundit_user)

    assert_equal 1, rows.size
    assert rows.all?(&:valid?), rows.flat_map(&:error_messages).join(", ")
  end

  test "a spreadsheet-cased enum value still coerces to the correct enum key" do
    tag = orphaned_tag
    csv = "Tag,Light Fitting Type,Quantity\n#{tag.full_tag},General,4\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Electrical::LightCcts.new(batch).dry_run_rows(pundit_user: @pundit_user)

    assert rows.all?(&:valid?), rows.flat_map(&:error_messages).join(", ")
    assert_equal "general", rows.first.record.light_fitting_type
  end

  test "tag not found is a hard per-row error" do
    csv = "Tag,Light Fitting Type,Quantity\nNOPE9999,general,4\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Electrical::LightCcts.new(batch).dry_run_rows(pundit_user: @pundit_user)
    refute rows.first.valid?
    assert_includes rows.first.error_messages, I18n.t("import.tagable.tag_not_found", tag: "NOPE9999")
  end

  test "a tag already assigned to another tagable is a hard per-row error" do
    tag = orphaned_tag
    create(:electrical_light_cct, tag: tag)
    csv = "Tag,Light Fitting Type,Quantity\n#{tag.full_tag},general,4\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Electrical::LightCcts.new(batch).dry_run_rows(pundit_user: @pundit_user)
    refute rows.first.valid?
    assert_includes rows.first.error_messages, I18n.t("import.tagable.tag_already_assigned", tag: tag.full_tag, model: Electrical::LightCct.model_name.human)
  end

  test "authorize! rejects a user without a role on the resolved tag's discipline" do
    tag = orphaned_tag
    other_user = create(:user)
    other_pundit_user = ApplicationPolicy::UserContext.new(other_user, @project)
    csv = "Tag,Light Fitting Type,Quantity\n#{tag.full_tag},general,4\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    assert_raises(Pundit::NotAuthorizedError) { Import::Electrical::LightCcts.new(batch).dry_run_rows(pundit_user: other_pundit_user) }
  end

  test "commit links the tagable to the resolved tag" do
    tag = orphaned_tag
    csv = "Tag,Light Fitting Type,Quantity\n#{tag.full_tag},general,4\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)
    importer = Import::Electrical::LightCcts.new(batch)
    rows = importer.dry_run_rows(pundit_user: @pundit_user)

    Import::Committer.new(importer: importer, rows: rows, partial: false).call

    tag.reload
    assert_equal "Electrical::LightCct", tag.tagable_type
    assert tag.tagable_id.present?
  end
end
