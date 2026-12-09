# frozen_string_literal: true

# Normalizes the one piece of extra, type-specific data a :data_snapshot
# Document needs - which Exportable model its own data snapshots pull
# from (see .claude/plans/export-engine.md and DataSnapshot.export_content)
# - out of Document's own table. Exists only for a :data_snapshot-storage
# Document; a :file one has nothing extra to carry here at all (see
# Document#data_snapshot_source and #data_snapshot_source_matches_storage_type).
class DataSnapshotSource < ApplicationRecord
  # === Associations ===
  belongs_to :document

  # === Constants ===
  enum :content_model, Constants.data_snapshot_source.content_model.to_h, prefix: true

  # The actual Exportable class a given content_model enum value names -
  # kept here (not inferred from the enum value itself) so the enum's
  # own keys never need to collide with Ruby constant syntax (e.g. "::").
  CONTENT_MODEL_CLASSES = {
    "electrical_demand" => "Electrical::Demand",
  }.freeze

  # === Validations ===
  validates :content_model, presence: true
  validate :content_model_immutable_once_in_use

  # === Public methods ===
  def content_model_class
    CONTENT_MODEL_CLASSES.fetch(content_model).constantize
  end

  private

    # === Private methods ===

    # Changing which model a document's snapshots are drawn from, once
    # any of its issues has started progressing, would make its existing
    # snapshots nonsensical to replay - same reasoning as
    # DocType#storage_type_immutable_once_in_use.
    def content_model_immutable_once_in_use
      return unless content_model_changed?
      return if document.nil?
      errors.add(:content_model, :locked_after_start) if document.issues.exists?
    end
end
