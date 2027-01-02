require "test_helper"

# Starter tests for Import::Electrical::Switchboards (see
# app/services/import/electrical/switchboards.rb) - mirrors
# Import::Electrical::Motors' own hand-written tests structurally, per
# Import::Electrical::Motors' own comment.
class Electrical::SwitchboardsTest < ActiveSupport::TestCase
  setup do
    @project = create(:project)
    @electrical = @project.disciplines.find_by!(name: "Electrical")
    @user = create(:user)
    @user.grant(:designer, @electrical)
    @pundit_user = ApplicationPolicy::UserContext.new(@user, @project)
  end

  def orphaned_tag(prefix: "SWB", serial: 1)
    create(:tag, :unique_tag, discipline: @electrical, prefix: prefix, serial: serial, suffix: "", tagable_type: "Electrical::Switchboard")
  end

  def build_batch(csv:, column_mapping:)
    create(:import_batch,
      user: @user, project: @project, discipline: @electrical,
      original_filename: "switchboards.csv", file_data: csv, column_mapping: column_mapping)
  end

  def default_mapping
    { "Tag" => "full_tag", "Voltage Rating" => "voltage_rating", "Busbar Rating" => "busbar_rating" }
  end

  test "resolves an existing, unassigned, correctly-typed tag by bare full_tag" do
    tag = orphaned_tag
    csv = "Tag,Voltage Rating,Busbar Rating\n#{tag.full_tag},600/1000V,630\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Electrical::Switchboards.new(batch).dry_run_rows(pundit_user: @pundit_user)

    assert_equal 1, rows.size
    assert rows.all?(&:valid?), rows.flat_map(&:error_messages).join(", ")
  end

  test "tag not found is a hard per-row error" do
    csv = "Tag,Voltage Rating,Busbar Rating\nNOPE9999,600/1000V,630\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Electrical::Switchboards.new(batch).dry_run_rows(pundit_user: @pundit_user)
    refute rows.first.valid?
    assert_includes rows.first.error_messages, I18n.t("import.tagable.tag_not_found", tag: "NOPE9999")
  end

  test "a tag already assigned to another tagable is a hard per-row error" do
    tag = orphaned_tag
    create(:electrical_switchboard, tag: tag)
    csv = "Tag,Voltage Rating,Busbar Rating\n#{tag.full_tag},600/1000V,630\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    rows = Import::Electrical::Switchboards.new(batch).dry_run_rows(pundit_user: @pundit_user)
    refute rows.first.valid?
    assert_includes rows.first.error_messages, I18n.t("import.tagable.tag_already_assigned", tag: tag.full_tag, model: Electrical::Switchboard.model_name.human)
  end

  test "authorize! rejects a user without a role on the resolved tag's discipline" do
    tag = orphaned_tag
    other_user = create(:user)
    other_pundit_user = ApplicationPolicy::UserContext.new(other_user, @project)
    csv = "Tag,Voltage Rating,Busbar Rating\n#{tag.full_tag},600/1000V,630\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)

    assert_raises(Pundit::NotAuthorizedError) { Import::Electrical::Switchboards.new(batch).dry_run_rows(pundit_user: other_pundit_user) }
  end

  test "commit links the tagable to the resolved tag" do
    tag = orphaned_tag
    csv = "Tag,Voltage Rating,Busbar Rating\n#{tag.full_tag},600/1000V,630\n"
    batch = build_batch(csv: csv, column_mapping: default_mapping)
    importer = Import::Electrical::Switchboards.new(batch)
    rows = importer.dry_run_rows(pundit_user: @pundit_user)

    Import::Committer.new(importer: importer, rows: rows, partial: false).call

    tag.reload
    assert_equal "Electrical::Switchboard", tag.tagable_type
    assert tag.tagable_id.present?
  end
end
