require "test_helper"

module Import
  class BaseTest < ActiveSupport::TestCase
    test "Import::Tags is registered under 'tags'" do
      assert_equal Import::Tags, Import::Base.registered("tags")
      assert_equal Import::Tags, Import::Base.registered(:tags)
    end

    test "an unknown importer key raises a clear error" do
      error = assert_raises(ArgumentError) { Import::Base.registered("not_a_real_importer") }
      assert_match "not_a_real_importer", error.message
    end

    test "the batch's tempfile survives a garbage collection between reads" do
      user = create(:user)
      project = create(:project)
      batch = create(:import_batch,
        user: user, project: project,
        original_filename: "tags.csv", file_data: "Tag Number,Stage\nPT0001A,5\n")
      importer = batch.importer

      # Regression test for a real bug: #batch_file_path used to return only
      # a path string, with no other reference keeping the underlying
      # Tempfile object alive - which meant it was eligible for GC (and its
      # finalizer unlinks the file) immediately, independent of whether
      # something was still reading from that path. Forcing a GC here
      # reproduced ENOENT on a real user file before the fix (Import::Base
      # now holds the Tempfile object itself in @batch_tempfile).
      importer.headers
      GC.start
      assert_equal ["Tag Number", "Stage"], importer.headers
    end

    # Regression test for a real bug: an enum column's setter raises
    # ArgumentError immediately on assignment for a value matching no
    # key - without #build_and_validate_record!'s own rescue, this
    # crashed the whole dry run instead of becoming one row's normal,
    # actionable resolution error.
    test "an enum value matching no key becomes a per-row resolution error, not a crash" do
      project = create(:project)
      electrical = project.disciplines.find_by!(name: "Electrical")
      user = create(:user)
      user.grant(:designer, electrical)
      pundit_user = ApplicationPolicy::UserContext.new(user, project)
      tag = create(:tag, :unique_tag, discipline: electrical, prefix: "MTR", serial: 1, suffix: "",
        tagable_type: "Electrical::Motor")
      batch = create(:import_batch,
        user: user, project: project, discipline: electrical,
        original_filename: "motors.csv",
        file_data: "Tag,Motor Type,Frame Size\n#{tag.full_tag},not_a_real_type,100\n",
        column_mapping: { "Tag" => "full_tag", "Motor Type" => "motor_type", "Frame Size" => "frame_size" })

      rows = Import::Electrical::Motors.new(batch).dry_run_rows(pundit_user: pundit_user)

      refute rows.first.valid?
      assert_match "not_a_real_type", rows.first.error_messages.join
    end
  end
end
