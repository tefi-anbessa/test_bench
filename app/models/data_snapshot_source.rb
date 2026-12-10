# frozen_string_literal: true

# Normalizes the one piece of extra, type-specific data a :data_snapshot
# Document needs - which Exportable model its own data snapshots pull
# from (see .claude/plans/export-engine.md and DataSnapshot.export_content)
# - out of Document's own table. Exists only for a :data_snapshot-storage
# Document; a :file one has nothing extra to carry here at all (see
# Document#data_snapshot_source and #data_snapshot_source_matches_storage_type).
#
# content_model stores the Exportable class's own name directly (e.g.
# "Electrical::Demand"), validated against the growing config/constants/
# exportable.yml registry - the same shape Tag#tagable_type already uses
# for the same kind of problem (see Constants.tagable) - rather than an
# integer enum plus a hand-maintained key => class name hash. A class name
# is itself a stable identifier here; it would only break if a model were
# ever renamed, same risk any polymorphic_type column already carries.
class DataSnapshotSource < ApplicationRecord
  # === Associations ===
  belongs_to :document

  # === Validations ===
  validates :content_model, presence: true, inclusion: { in: Constants.exportable }
  validate :content_model_immutable_once_in_use

  # === Class methods ===

  # [label, value] pairs for the content_model select - label is each
  # class's own index page title (e.g. "Load List"), the one place the
  # app already names "every record of this type" the way a user would
  # recognize it, rather than a second, parallel translation to maintain.
  def self.content_model_options
    Constants.exportable.map { |class_name| [content_model_label(class_name), class_name] }
  end

  def self.content_model_label(class_name)
    return "" if class_name.blank?
    parts = class_name.constantize.model_name.i18n_key.to_s.split("/")
    parts[-1] = parts[-1].pluralize
    I18n.t("#{parts.join('.')}.index.title")
  end

  # === Public methods ===
  def content_model_class
    content_model.constantize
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
