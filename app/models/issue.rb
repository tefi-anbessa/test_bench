# frozen_string_literal: true

class Issue < ApplicationRecord

  # === Mixins ===

  # === Constants ===

  # === Gem macros ===

  # === Attributes ===
  # Lock the milestone (and therefore which workflow governs it) after
  # creation - changing it after transitions have already fired against
  # the original workflow would leave current_stage pointing nowhere.
  attr_readonly :compliance_strategy_step_id

  # === Associations ===
  belongs_to :document
  has_one :discipline, through: :document
  has_one :project, through: :discipline

  belongs_to :source_format, optional: true

  belongs_to :compliance_strategy_step, class_name: "ComplianceStrategies::Step", optional: true
  belongs_to :current_stage, class_name: "Workflows::Stage", optional: true
  has_many :transition_events, as: :issuable, class_name: "Workflows::TransitionEvent"

  # === Scopes ===

  # === Validations ===
  validates :code, presence: true,
    length: { maximum: 10 },
    uniqueness: { scope: :document_id }
  validates :reason, presence: true,
    length: { maximum: 50 }
  # Existing issues predate this feature and are left without a milestone -
  # only required going forward, not retroactively (see
  # docs/ROLES_AND_PERMISSIONS.md's Issue section on the pending rethink).
  validates :compliance_strategy_step, presence: true, on: :create

  # === Callbacks ===
  before_validation :set_initial_stage

  # === Class methods ===

  # Placeholder - see docs/ROLES_AND_PERMISSIONS.md's Issue section. Issue
  # permissions are expected to be rethought once real issue workflows are
  # added; this just matches every other non-catalog discipline resource
  # for now.
  def self.required_role
    :designer
  end

  # === Class methods - Queries ===
  # Provide SQL for ordering documents in the navigator
  def self.navigator_order_sql
    <<~SQL.squish
      documents.doc_number ASC,
      issues.code ASC
    SQL
  end

  def self.navigator_order
    [
      { table: "documents", column: "doc_number", direction: :asc, nulls: :first },
      { table: :base, column: "code", direction: :asc }
    ]
  end

  # === Public methods ===
  def label
    code
  end

  def long_label
    [document.doc_number, code].join(" ")
  end

  private

    # === Private methods ===

    # An issue's starting stage is always its milestone's workflow's own
    # initial stage - never user-chosen. Resolved through workflow_for so
    # a project that's cloned its own bespoke workflow for this milestone
    # gets that one, not the standard.
    def set_initial_stage
      return if compliance_strategy_step.blank? || current_stage.present?
      self.current_stage = compliance_strategy_step.workflow_for(project).initial_stage
    end

    def self.ransackable_attributes(auth_object = nil)
      [:code, :reason, :created_at, :updated_at]
    end

    def self.ransackable_associations(auth_object = nil)
      [:document, :source_format, :project]
    end
end
