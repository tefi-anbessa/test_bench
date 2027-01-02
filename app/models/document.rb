# frozen_string_literal: true
class Document < ApplicationRecord
  # === Mixins ===
  include PaperTrailHistory
  include Exportable

  # === Constants ===
  # Index can be reached scoped to either parent - discipline is this
  # record's own true, direct parent (indirect, via doc_type); project is
  # a broader, index-only convenience. Order matters - see
  # CableType::NESTED_SCOPES.
  NESTED_SCOPES = %i[discipline project].freeze

  # === Gem macros ===
  # Record all changes to this model's data
  has_paper_trail

  # === Attributes ===
  # Transient, not a DB column - lets a throwaway/unsaved Document used only
  # for a policy check (e.g. "can this user create a document in this
  # discipline", from a discipline's own show page, before any doc_type is
  # chosen) resolve #discipline without one. See #doc_type_matches_discipline
  # below for why this can't just be trusted blindly once a real doc_type is
  # also present - mirrors Cable#creation_discipline for the same shape of
  # problem (discipline normally derived, not resolvable yet pre-selection).
  attr_accessor :creation_discipline

  # === Associations ===
  belongs_to :doc_type
  has_one :discipline, through: :doc_type
  has_one :project, through: :discipline
  has_many :issues, dependent: :destroy
  # Which Change Orders list this document among their affected documents
  # (see ChangeManagement::OrderDocument) - lets an Issue's own
  # change_order_id selector be scoped to Orders that already cover this
  # document, rather than every Order in the project.
  has_many :order_documents, class_name: "ChangeManagement::OrderDocument", dependent: :destroy
  has_many :orders, through: :order_documents, source: :order, class_name: "ChangeManagement::Order"
  # Only a :data_snapshot-storage document has one of these at all - see
  # DataSnapshotSource and the presence/absence validations below.
  # reject_if: :all_blank - the form's content_model select always submits
  # something (even "no selection"), and the nested object must not get
  # built from that alone for a :file doc type (which requires none).
  has_one :data_snapshot_source, dependent: :destroy
  accepts_nested_attributes_for :data_snapshot_source, reject_if: :all_blank

  # === Scopes ===
  # default_scope { order(:doc_number) }

  # === Validations ===
  validates :title, presence: true, length: { maximum: 50 }
  validate :doc_type_matches_discipline
  validate :doc_type_change_allowed, on: :update
  validates :data_snapshot_source, presence: true, if: -> { doc_type&.storage_type_data_snapshot? }
  validates :data_snapshot_source, absence: true, if: -> { doc_type&.storage_type_file? }

  # === Callbacks ===
  # The serial and doc_number are assigned at creation, and reassigned in
  # the new doc type's sequence when the doc type changes (only allowed
  # while the document has no issues - see #doc_type_change_allowed).
  around_create :set_document_number
  around_update :set_document_number, if: :will_save_change_to_doc_type_id?

  # === Class methods ===
  def self.required_role
    :designer
  end

  def self.swatch
    Swatch.find_by(name: "app_theme")
  end

  # === Class methods - Queries ===
  # Provide SQL for ordering documents in the navigator
  def self.navigator_order_sql
    <<~SQL.squish
      projects.code ASC,
      disciplines.sort_order ASC,
      doc_types.code ASC,
      documents.serial ASC
    SQL
  end

  # === Public methods ===
  def discipline
    creation_discipline || super
  end

  # #project is through: :discipline, which is itself through: :doc_type -
  # Rails resolves a through-chain via its own association reflections, not
  # by calling #discipline above, so the creation_discipline override has
  # to be repeated here too for policy checks on a doc_type-less draft to
  # resolve a project at all.
  def project
    creation_discipline&.project || super
  end

  def label
    doc_number
  end

  # Which Exportable model (and class) this document's own data
  # snapshots are drawn from - nil for a :file-storage document, which
  # has no data_snapshot_source at all (see DataSnapshot.export_content).
  delegate :content_model, :content_model_class, to: :data_snapshot_source, allow_nil: true

  # The most recent transition fired on any of this document's issues -
  # used to show the document's current snapshot content (see
  # DataSnapshot.content_as_of and .claude/plans/export-engine.md).
  def latest_transition_event
    Workflows::TransitionEvent.where(issuable_type: "Issue", issuable_id: issues.select(:id))
      .order(created_at: :desc).first
  end

  # Whether any of this document's issues still has somewhere left to go
  # in its workflow (see Workflows::Stage#terminal?) - a new revision
  # shouldn't be started while an existing one is still in progress. An
  # issue with no current_stage at all (no workflow - pre-feature data,
  # or one never given a milestone) doesn't count as in progress; a join
  # on current_stage already excludes it.
  def issue_in_progress?
    issues.joins(current_stage: :transitions).exists?
  end

  def long_label
    # Document number already includes discipline.code
    doc_number
  end

  # Columns a spreadsheet export can be grouped by - see
  # Exportable.export_group_by_keys.
  def self.export_group_by_keys
    %w[discipline doc_type]
  end

  # Exportable's row shape for this record (see
  # app/models/concerns/exportable.rb). revision is the revision code of
  # the document's most recently created issue - blank before its first.
  def export_row
    {
      "id" => id,
      "doc_number" => doc_number,
      "title" => title,
      "doc_type" => doc_type.label,
      "discipline" => discipline.label,
      "revision" => issues.max_by(&:created_at)&.revision_code,
      "notes" => notes,
    }
  end

  private

    # === Private methods ===
    def doc_type_matches_discipline
      return if doc_type.blank? || creation_discipline.blank?
      return if doc_type.discipline == creation_discipline
      errors.add(:doc_type, I18n.t("activerecord.errors.models.document.attributes.doc_type.discipline_mismatch"))
    end

    # A document's number is issued outside the app once it has any issue,
    # so the doc type (and therefore the number) is fixed from then on. The
    # doc type may only move within the document's own discipline.
    def doc_type_change_allowed
      return unless will_save_change_to_doc_type_id?

      if issues.exists?
        errors.add(:doc_type, :locked_after_start)
      elsif doc_type.present? && doc_type.discipline_id != DocType.find_by(id: doc_type_id_in_database)&.discipline_id
        errors.add(:doc_type, :discipline_mismatch)
      end
    end

    def set_document_number
      Document.transaction do
        # Locking the doc type's own row makes numbering within a doc type
        # take turns, including when it has no documents yet.
        doc_type.lock!

        # Now safely set serial and doc_number
        max_serial = Document.where(doc_type_id: doc_type_id).maximum(:serial) || 0
        self.serial = max_serial.to_i + 1
        
        separator = Constants.document.separator
        self.doc_number = "#{discipline.project.label}#{separator}#{discipline.code}#{separator}#{doc_type.code}#{separator}#{serial.to_s.rjust(Constants.document.serial_digits, '0')}"
        
        # Continue with the create (yield runs the actual save)
        yield
      end
    end

    def self.ransackable_attributes(auth_object = nil)
      ["serial", "doc_number", "title", "notes", "created_at", "updated_at"]
    end

    def self.ransackable_associations(auth_object = nil)
      ["discipline", "doc_type", "issues"]
    end
end
