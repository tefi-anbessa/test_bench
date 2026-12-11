# frozen_string_literal: true

# One transition's frozen content for a driver-2 Issue (see
# .claude/plans/export-engine.md) - belongs to a Workflows::TransitionEvent,
# never to an Issue directly, so every fired transition gets its own
# permanent record of what the document looked like at that exact moment.
#
# Which of #data/#file is populated is decided entirely by the owning
# DocType#storage_type, not per row - see #payload_matches_storage_type.
# For a :data_snapshot DocType, the terminal transition's row holds the
# full content directly in #data; every other row holds a diff against
# the content as of the previous transition (see .content_as_of) - full
# copies at every transition would mean storing the same large,
# mostly-unchanged collection over and over.
class DataSnapshot < ApplicationRecord
  # === Associations ===
  belongs_to :transition_event, class_name: "Workflows::TransitionEvent"
  has_one_attached :file

  # === Validations ===
  validate :payload_matches_storage_type

  # === Class methods ===

  # Reconstructs the full content as of a given transition. A full
  # snapshot (the terminal transition) is read directly; any other
  # transition's content is rebuilt by replaying every diff for this
  # issuable from the start. This is the one piece of this feature that
  # would silently corrupt the compliance record if it were wrong, not
  # just misrender something - covered by a dedicated round-trip test,
  # not just incidental coverage elsewhere.
  def self.content_as_of(transition_event)
    return [] if transition_event.nil?

    snapshot = find_by!(transition_event: transition_event)
    return snapshot.data if snapshot.full_snapshot?

    state = {}
    previous_events_including_this_one(transition_event).each do |te|
      apply_diff!(state, te.data_snapshot&.data)
    end
    state.values
  end

  # Called from IssuesController#perform_transition, inside its existing
  # transaction, once the transition itself has already succeeded.
  # Branches entirely on the owning DocType#storage_type - nothing else
  # about firing a transition differs either way.
  def self.capture_for!(transition_event, file: nil, file_unchanged: false)
    transaction do
      doc_type = transition_event.issuable.document.doc_type
      if doc_type.storage_type_data_snapshot?
        capture_data_snapshot!(transition_event)
      else
        capture_file_snapshot!(transition_event, file: file, file_unchanged: file_unchanged)
      end
    end
  end

  # The current content for a :data_snapshot document - whichever
  # Exportable model its own DataSnapshotSource names (see
  # Document#content_model_class), scoped to the document's discipline.
  def self.export_content(document)
    document.content_model_class.export_scope(document.discipline).map(&:export_row)
  end

  private_class_method def self.capture_data_snapshot!(transition_event)
    document = transition_event.issuable.document
    full = transition_event.transition.to_stage.terminal?
    content = export_content(document)
    data = full ? content : diff(content_as_of(previous_event_for(transition_event)), content)
    create!(transition_event: transition_event, full_snapshot: full, data: data, schema_version: "1")
  end

  # A genuinely new upload replaces the issuable's own current file first
  # (creating a fresh blob); an explicit "no changes" confirmation leaves
  # it untouched. Either way, this snapshot then attaches whatever blob
  # is now current on the issuable - attaching the same blob to both the
  # issuable's own #file and this new snapshot's #file doesn't duplicate
  # storage, since ActiveStorage blobs are content-addressed and
  # reference-counted by their attachments, so this snapshot keeps that
  # blob alive even after the issuable's own pointer is later replaced by
  # a future transition's upload.
  private_class_method def self.capture_file_snapshot!(transition_event, file:, file_unchanged:)
    issuable = transition_event.issuable
    issuable.file.attach(file) if file
    snapshot = new(transition_event: transition_event, file_unchanged: file_unchanged)
    snapshot.file.attach(issuable.file.blob)
    snapshot.save!
    snapshot
  end

  private_class_method def self.previous_event_for(transition_event)
    transition_event.issuable.transition_events
      .where(created_at: ...transition_event.created_at)
      .order(:created_at).last
  end

  private_class_method def self.previous_events_including_this_one(transition_event)
    transition_event.issuable.transition_events
      .where(created_at: ..transition_event.created_at)
      .order(:created_at)
  end

  # Applies one transition's diff onto an in-progress id => row accumulator.
  private_class_method def self.apply_diff!(state, diff)
    return state if diff.nil?
    Array(diff["added"]).each { |row| state[row["id"]] = row }
    Array(diff["removed"]).each { |id| state.delete(id) }
    Array(diff["changed"]).each { |change| state[change["id"]] = change["to"] }
    state
  end

  # The added/removed/changed delta between two full content arrays, each
  # a list of row hashes with their own stable "id" key (free - whatever
  # live records a real content generator produces already have one).
  private_class_method def self.diff(old_content, new_content)
    old_by_id = old_content.index_by { |row| row["id"] }
    new_by_id = new_content.index_by { |row| row["id"] }

    added = new_by_id.except(*old_by_id.keys).values
    removed = old_by_id.except(*new_by_id.keys).keys
    changed = (old_by_id.keys & new_by_id.keys).filter_map do |id|
      next if old_by_id[id] == new_by_id[id]
      { "id" => id, "from" => old_by_id[id], "to" => new_by_id[id] }
    end

    { "added" => added, "removed" => removed, "changed" => changed }
  end

  def payload_matches_storage_type
    doc_type = transition_event&.issuable&.document&.doc_type
    return if doc_type.nil?
    # data.nil?, not data.blank? - an empty array is a legitimately
    # captured "nothing here" result (e.g. a document with no matching
    # live rows yet), not missing data. Only the column's unset default
    # means capture never actually happened.
    errors.add(:data, :blank) if doc_type.storage_type_data_snapshot? && data.nil?
    errors.add(:file, :blank) if doc_type.storage_type_file? && !file.attached?
  end
end
