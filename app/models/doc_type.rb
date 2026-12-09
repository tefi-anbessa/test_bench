# frozen_string_literal: true
class DocType < ApplicationRecord
  
  # === Mixins ===
  include PaperTrailHistory

  # === Constants ===
  enum :storage_type, Constants.doc_type.storage_type.to_h, prefix: true
  # Index can be reached scoped to either parent - discipline is this
  # record's own true, direct parent; project is a broader, index-only
  # convenience. Order matters - see CableType::NESTED_SCOPES.
  NESTED_SCOPES = %i[discipline project].freeze

  # === Gem macros ===
  # Record all changes to this model's data
  has_paper_trail

  # === Attributes ===

  # === Associations ===
  belongs_to :discipline
  has_one :project, through: :discipline
  has_many :documents, dependent: :destroy
  belongs_to :compliance_strategy

  # === Scopes ===

  # === Validations ===
  validates :storage_type, presence: true
  validates :code, presence: true, length: { maximum: 6 }
  validates :name, presence: true, length: { maximum: 50 } 

  validates :code, uniqueness: { scope: :discipline_id }
  validates :compliance_strategy, presence: true
  validate :storage_type_immutable_once_in_use

  # === Callbacks ===

  # === Class methods ===
  def self.swatch
    Swatch.find_by(name: "app_theme")
  end
  
  def self.required_role
    :data_controller
  end

  # === Class methods - Queries ===
  # Provide SQL for ordering doc types in the navigator
  def self.navigator_order_sql
    <<~SQL.squish
      projects.code ASC,
      disciplines.sort_order ASC,
      doc_types.code ASC
    SQL
  end

  # === Public methods ===
  def label
    code
  end

  def long_label
    "#{discipline.code}: #{code}"
  end

  # First real content generator (see .claude/plans/export-engine.md) -
  # the discipline's current load list: every Electrical::Demand whose
  # tag belongs to this document's discipline. Every other DocType still
  # has no generator of its own; wiring one up for a different kind of
  # document is separate future work.
  def generate_snapshot_content(document)
    Electrical::Demand.with_tags
      .where(tags: { discipline_id: document.discipline.id })
      .order("electrical_demands.id")
      .map do |demand|
        {
          "id" => demand.id,
          "tag" => demand.full_tag,
          "service" => demand.service,
          "basis" => demand.basis,
          "config" => demand.config,
          "supply" => demand.supply&.to_f,
          "current" => demand.current&.to_f,
          "power" => demand.power&.to_f,
          "power_factor" => demand.power_factor&.to_f,
          "vector" => demand.vector&.to_f,
          "duty" => demand.duty&.to_f,
        }
      end
  end

  private

    # === Private methods ===

    # storage_type decides how every Issue under this DocType freezes its
    # content at each workflow transition (see
    # .claude/plans/export-engine.md) - changing it after real data or
    # files already exist under the old mechanism would orphan or
    # misinterpret them, the same reasoning as
    # Issue#workflow_immutable_once_started.
    #
    # documents.joins(:issues).exists?, not documents.any? { |d|
    # d.issues.exists? } - this same validation runs on every save
    # including this record's own initial create (when documents is
    # correctly empty), which loads and caches the plain #documents
    # association on this instance; a later #any? call on the same
    # instance would silently reuse that stale cached empty array rather
    # than re-querying. #joins returns a fresh relation each time, so
    # #exists? always hits the database.
    def storage_type_immutable_once_in_use
      return unless storage_type_changed?
      return unless documents.joins(:issues).exists?
      errors.add(:storage_type, :locked_after_start)
    end

    def self.ransackable_attributes(auth_object = nil)
      [:code, :name, :description, :created_at, :updated_at, :storage_type]
    end

    def self.ransackable_associations(auth_object = nil)
      [:discipline, :documents]
    end
end
