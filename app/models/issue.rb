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

  # Per-issue override of the milestone's standard Workflow - see
  # #effective_workflow and .claude/plans/workflow-engine.md for why this
  # lives here rather than anywhere shared in the catalog chain.
  belongs_to :workflow, optional: true

  # The Change Order that authorized this revision, if any - absent for
  # an informal correction, shared through the normal revision history
  # with no extra gate (see docs/ROLES_AND_PERMISSIONS.md's Change
  # Management section and .claude/plans/change-management-engine.md).
  # Never a Proposal - at proposal time no concrete revision exists yet
  # to link to.
  belongs_to :change_order, class_name: "ChangeManagement::Order", optional: true

  # The current, live file for a :file-storage_type DocType (see
  # .claude/plans/export-engine.md) - set at creation, only ever replaced
  # or reconfirmed afterward by firing a transition, never edited
  # directly on this record outside those two paths.
  has_one_attached :file

  # === Scopes ===

  # === Validations ===
  validates :revision_code, presence: true,
    length: { maximum: 10 },
    uniqueness: { scope: :document_id }
  validates :reason, presence: true,
    length: { maximum: 50 }
  # Existing issues predate this feature and are left without a milestone -
  # only required going forward, not retroactively (see
  # docs/ROLES_AND_PERMISSIONS.md's Issue section on the pending rethink).
  validates :compliance_strategy_step, presence: true, on: :create
  # Only a :file-storage_type DocType needs a file at all - a
  # :data_snapshot one has no file to upload, ever (see DocType#storage_type).
  validates :file, presence: true, on: :create, if: -> { document&.doc_type&.storage_type_file? }
  validate :workflow_belongs_to_own_project
  validate :workflow_immutable_once_started, on: :update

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
      issues.revision_code ASC
    SQL
  end

  def self.navigator_order
    [
      { table: "documents", column: "doc_number", direction: :asc, nulls: :first },
      { table: :base, column: "revision_code", direction: :asc }
    ]
  end

  # === Public methods ===
  def label
    revision_code
  end

  def long_label
    [document.doc_number, revision_code].join(" ")
  end

  # The workflow this issue is actually running - its own override if one
  # is set, else its milestone's standard workflow. Everything that needs
  # "the workflow for this issue" (the initial stage below,
  # Workflows::TransitionPolicy) calls this, never
  # compliance_strategy_step.workflow directly.
  def effective_workflow
    workflow || compliance_strategy_step&.workflow
  end

  # True once this issue has reached a terminal stage - nobody can
  # transition it any further, so its content is final and it becomes
  # read-only (see IssuePolicy#edit?). An issue with no current_stage at
  # all (no milestone, or predating this feature - see the
  # compliance_strategy_step validation above) is never considered
  # complete; it simply has no workflow to complete.
  def workflow_complete?
    current_stage.present? && current_stage.terminal?
  end

  # Candidate workflows for the override picker - every workflow the
  # issue's own project owns (deliberately not filtered out, for
  # flexibility - see .claude/plans/workflow-engine.md), sorted so clones
  # of this issue's own standard workflow surface first.
  def workflow_override_candidates
    return Workflow.none if project.nil? || compliance_strategy_step.nil?
    standard = compliance_strategy_step.workflow
    project.workflows.sort_by { |candidate| candidate.cloned_from_id == standard.id ? 0 : 1 }
  end

  private

    # === Private methods ===

    # An issue's starting stage is always its effective workflow's own
    # initial stage - never user-chosen.
    def set_initial_stage
      return if compliance_strategy_step.blank? || current_stage.present?
      self.current_stage = effective_workflow&.initial_stage
    end

    # The override, if set, must belong to this issue's own project - a
    # data_controller/project_admin can only point an issue at a workflow
    # their own project owns, never another project's private clone.
    def workflow_belongs_to_own_project
      return if workflow.nil?
      return if workflow.project == project
      errors.add(:workflow_id, I18n.t("activerecord.errors.custom.cross_scope_reference",
        scope_name: Project.model_name.human))
    end

    # Changing which workflow governs an issue after it has actually
    # started progressing would leave current_stage pointing nowhere in
    # the new graph - mirrors the app's existing "cannot change X
    # association once set" pattern (see Tag's change_tagable).
    def workflow_immutable_once_started
      return unless workflow_id_changed?
      return unless transition_events.exists?
      errors.add(:workflow_id, :locked_after_start)
    end

    def self.ransackable_attributes(auth_object = nil)
      ["revision_code", "reason", "created_at", "updated_at"]
    end

    def self.ransackable_associations(auth_object = nil)
      ["document", "source_format", "project", "change_order"]
    end
end
