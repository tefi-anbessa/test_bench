require "test_helper"

class DataSnapshotTest < ActiveSupport::TestCase
  def setup
    @issue = create(:issue) # default doc_type storage_type: data_snapshot
    @stage1 = @issue.current_stage
    @workflow = @stage1.workflow
    @stage2 = create(:workflow_stage, workflow: @workflow)
    @stage3 = create(:workflow_stage, workflow: @workflow)
    @stage4 = create(:workflow_stage, workflow: @workflow)
    @transition1 = create(:workflow_transition, from_stage: @stage1, to_stage: @stage2)
    @transition2 = create(:workflow_transition, from_stage: @stage2, to_stage: @stage3)
    @transition3 = create(:workflow_transition, from_stage: @stage3, to_stage: @stage4)
  end

  def fire(transition, issuable: @issue)
    event = create(:workflow_transition_event, issuable: issuable, transition: transition)
    issuable.update!(current_stage: transition.to_stage)
    event
  end

  def build_file_issue
    doc_type = create(:doc_type, storage_type: :file)
    document = create(:document, doc_type: doc_type)
    create(:issue, document: document, file: sample_file)
  end

  def sample_file
    { io: File.open(Rails.root.join("app/assets/images/HAL9000.jpg")),
      filename: "HAL9000.jpg", content_type: "image/jpeg" }
  end

  test "payload_matches_storage_type requires data for a data_snapshot doc type" do
    event = fire(@transition1)
    snapshot = build(:data_snapshot, transition_event: event, data: nil)
    refute snapshot.valid?
    assert_includes snapshot.errors[:data], I18n.t("errors.messages.blank")
  end

  test "payload_matches_storage_type requires a file for a file doc type" do
    file_issue = build_file_issue
    stage = file_issue.current_stage
    next_stage = create(:workflow_stage, workflow: stage.workflow)
    transition = create(:workflow_transition, from_stage: stage, to_stage: next_stage)
    event = fire(transition, issuable: file_issue)

    snapshot = build(:data_snapshot, transition_event: event, data: nil)
    refute snapshot.valid?
    assert_includes snapshot.errors[:file], I18n.t("errors.messages.blank")
  end

  test "content_as_of replays the full diff chain correctly, independent of the terminal's own full copy" do
    event1 = fire(@transition1)
    create(:data_snapshot, transition_event: event1, full_snapshot: false,
      data: { "added" => [{ "id" => 1, "name" => "Row A" }, { "id" => 2, "name" => "Row B" }],
              "removed" => [], "changed" => [] })

    event2 = fire(@transition2)
    create(:data_snapshot, transition_event: event2, full_snapshot: false,
      data: { "added" => [{ "id" => 3, "name" => "Row C" }],
              "removed" => [1],
              "changed" => [{ "id" => 2, "from" => { "id" => 2, "name" => "Row B" },
                               "to" => { "id" => 2, "name" => "Row B Updated" } }] })

    event3 = fire(@transition3)
    # Deliberately unrelated to the diff chain above - a terminal
    # transition's full copy is read directly, never replayed, so it has
    # no obligation to agree with what replaying the prior diffs would
    # produce.
    terminal_content = [{ "id" => 9, "name" => "Independently captured" }]
    create(:data_snapshot, transition_event: event3, full_snapshot: true, data: terminal_content)

    assert_equal [{ "id" => 1, "name" => "Row A" }, { "id" => 2, "name" => "Row B" }],
      DataSnapshot.content_as_of(event1)

    assert_equal [{ "id" => 2, "name" => "Row B Updated" }, { "id" => 3, "name" => "Row C" }],
      DataSnapshot.content_as_of(event2)

    assert_equal terminal_content, DataSnapshot.content_as_of(event3)
  end

  test "export_content returns the document's content_model class's exported rows for its discipline" do
    # Electrical::LightCct's tag must belong to a discipline actually named
    # "Electrical" (see Discipline#accepts_tagable_type?) - @issue's own
    # document discipline is a plain, unnamed factory discipline, so this
    # needs its own. A new project auto-creates every standard discipline
    # (see the :project factory), "Electrical" among them.
    electrical_discipline = create(:project).disciplines.find_by!(name: "Electrical")
    document = create(:document, discipline: electrical_discipline)
    demand = create(:electrical_demand,
      demandable: create(:electrical_light_cct, discipline: electrical_discipline))
    create(:electrical_demand, demandable: create(:electrical_light_cct)) # other discipline

    content = DataSnapshot.export_content(document)

    assert_equal [demand.export_row], content
  end

  test "export_content works for any Exportable model a document's content_model names, not just Electrical::Demand" do
    electrical_discipline = create(:project).disciplines.find_by!(name: "Electrical")
    document = create(:document, discipline: electrical_discipline,
      data_snapshot_source: build(:data_snapshot_source, content_model: "Electrical::Switchboard"))
    switchboard = create(:electrical_switchboard, discipline: electrical_discipline)
    create(:electrical_switchboard) # other discipline

    content = DataSnapshot.export_content(document)

    assert_equal [switchboard.export_row], content
  end

  test "capture_for! stores a full snapshot only at the terminal transition" do
    event1 = fire(@transition1)
    refute DataSnapshot.capture_for!(event1).full_snapshot?

    event2 = fire(@transition2)
    refute DataSnapshot.capture_for!(event2).full_snapshot?

    event3 = fire(@transition3)
    assert DataSnapshot.capture_for!(event3).full_snapshot?
  end

  test "capture_for! attaches a new file and updates the issuable's own current file" do
    file_issue = build_file_issue
    stage = file_issue.current_stage
    next_stage = create(:workflow_stage, workflow: stage.workflow)
    transition = create(:workflow_transition, from_stage: stage, to_stage: next_stage)
    event = fire(transition, issuable: file_issue)

    snapshot = DataSnapshot.capture_for!(event, file: sample_file_upload)

    assert snapshot.file.attached?
    refute snapshot.file_unchanged?
    assert_equal snapshot.file.blob, file_issue.reload.file.blob
  end

  test "capture_for! references the issuable's existing file when confirmed unchanged" do
    file_issue = build_file_issue
    original_blob = file_issue.file.blob
    stage = file_issue.current_stage
    next_stage = create(:workflow_stage, workflow: stage.workflow)
    transition = create(:workflow_transition, from_stage: stage, to_stage: next_stage)
    event = fire(transition, issuable: file_issue)

    snapshot = DataSnapshot.capture_for!(event, file_unchanged: true)

    assert snapshot.file_unchanged?
    assert_equal original_blob, snapshot.file.blob
    assert_equal original_blob, file_issue.reload.file.blob
  end

  private

    def sample_file_upload
      tempfile = Tempfile.new(["hal9000", ".jpg"])
      tempfile.binmode
      tempfile.write(File.binread(Rails.root.join("app/assets/images/HAL9000.jpg")))
      tempfile.rewind
      ActionDispatch::Http::UploadedFile.new(
        tempfile: tempfile, filename: "HAL9000.jpg", type: "image/jpeg")
    end
end
