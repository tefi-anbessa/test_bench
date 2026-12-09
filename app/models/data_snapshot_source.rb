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
    "electrical_switchboard" => "Electrical::Switchboard",
  }.freeze

  # === Validations ===
  validates :content_model, presence: true
  validate :content_model_immutable_once_in_use

  # === Class methods ===

  # Overrides ApplicationRecord's default (activerecord.attributes.*.
  # content_models.*) - a content_model value names exactly one Exportable
  # class (see CONTENT_MODEL_CLASSES), and that class's own index page
  # title already names "every record of this type" - exactly what's
  # being exported - so there's nothing for a second, parallel per-value
  # translation to add. Reuses that title rather than the plainer
  # model_name.human(count: 2) because it's the one place the app already
  # names this collection the way a user would recognize it (e.g. "Load
  # List", not just "Loads") - at the cost of assuming every Exportable
  # model has a real index view to borrow a title from. If a future
  # model doesn't, this raises (missing translation) rather than silently
  # falling back - a reasonable prompt to give it one.
  def self.human_enum_name(enum_name, enum_value)
    return super unless enum_name.to_s == "content_model"
    return "" if enum_value.nil?
    klass = CONTENT_MODEL_CLASSES.fetch(enum_value).constantize
    parts = klass.model_name.i18n_key.to_s.split("/")
    parts[-1] = parts[-1].pluralize
    I18n.t("#{parts.join('.')}.index.title")
  end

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
