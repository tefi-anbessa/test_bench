# frozen_string_literal: true
module ChangeManagement
  class Order < Base
  # === Mixins ===
    include WorkflowProgressable
    include CompletesParentTransition

  # === Constants ===
    # Fixed single nesting - see NestedResourcesController#nesting.
    NESTED_SCOPES = %i[project].freeze
    # enum declarations

  # === Gem macros ===
    has_paper_trail

  # === Attributes ===
    # project is set automatically at build time (same as Proposal - see
    # its own comment). The originating proposal is foundational -
    # changing either after the fact would leave this order's own
    # workflow progression attached to the wrong context.
    attr_readonly :project_id, :proposal_id

  # === Associations ===
    belongs_to :project
    belongs_to :proposal, class_name: "ChangeManagement::Proposal"
    has_many :order_documents, class_name: "ChangeManagement::OrderDocument", dependent: :destroy
    has_many :documents, through: :order_documents
    has_many_attached :files
    has_many :issues, foreign_key: :change_order_id, dependent: :nullify

  # === Scopes ===

  # === Validations ===
    # Presence validation for required fields.
    validates :proposal, presence: true

    # Uniqueness validation for unique fields.
    validates :proposal, uniqueness: true

    # Defensive - same idiom as Proposal#request_belongs_to_own_project.
    validate :proposal_belongs_to_own_project

  # === Callbacks ===
    # prepend: true - must run before WorkflowProgressable's own
    # before_validation :set_initial_stage (registered when the concern
    # was included, above), which needs #workflow already set to pick
    # an initial stage. Same idiom as ChangeManagement::Request's own
    # #set_default_workflow.
    before_validation :set_default_workflow, prepend: true
    after_create :copy_proposal_documents

  # === Class methods ===
    # See Proposal::STANDARD_WORKFLOW_CODE/.workflow_candidates - same
    # shape, different seeded code (see db/seeds/change_management.rb).
    STANDARD_WORKFLOW_CODE = "change_order_implementation"

    # CompletesParentTransition's own macro (see its comment) - creating
    # an Order completes the originating Proposal's "approve_to_order"
    # transition (ChangeManagement::Proposal's own workflow_action
    # declaration is the other half - where firing that transition
    # navigates to, before this Order exists at all).
    completes_parent_transition :proposal, code: "approve_to_order"

    def self.workflow_candidates(project)
      standard = Workflow.find_by(code: STANDARD_WORKFLOW_CODE, project: nil)
      return Workflow.none if standard.nil?
      Workflow.where(id: standard.id).or(Workflow.where(project: project, cloned_from_id: standard.id))
    end

  # === Class methods - Queries ===
    # Provide SQL for ordering records in the navigator
    def self.navigator_order_sql
      "change_management_orders.created_at ASC"
    end

  # === Public methods ===
    # Order does not get its own independent discipline field - it
    # delegates to its originating Proposal's (see
    # .claude/plans/change-management-engine.md). project is a real
    # column (see Attributes above), not delegated, but always equal to
    # proposal.project by construction - enforced defensively by
    # #proposal_belongs_to_own_project below.
    # allow_nil: true - NestedResourcesController#index_resource builds a
    # blank probe record (no proposal set at all) to compute permissions
    # once for a whole index listing of rows that share one answer; that
    # probe must resolve #discipline to nil, not raise.
    delegate :discipline, :request, to: :proposal, allow_nil: true

    # request&. - index pages build a blank probe record (no proposal, so
    # no request) purely to compute the "New Order" button's
    # permissions/label; see NestedResourcesController#index_resource.
    def label
      "CO #{request&.serial}"
    end

    def long_label
      "#{project.label}: CO-#{request&.serial}"
    end

  # === Private methods ===
    private

    # Prefers the project's own clone of the standard workflow if one
    # exists, falling back to the global standard - same idiom as
    # ChangeManagement::Request's own #set_default_workflow (Proposal's
    # own workflow_id select has this same gap, left alone for now).
    def set_default_workflow
      return if workflow.present? || project.blank?
      self.workflow = self.class.workflow_candidates(project).where.not(project: nil).first ||
        self.class.workflow_candidates(project).where(project: nil).first
    end

    # Defaults this order's affected-documents list to a copy of its
    # proposal's own, at creation only (a one-time copy, not a live
    # link) - independently editable afterward, since the authorized
    # scope of work can end up narrower or wider than what was proposed.
    def copy_proposal_documents
      proposal.documents.find_each do |document|
        order_documents.create!(document: document)
      end
    end

    def proposal_belongs_to_own_project
      return if proposal.blank? || project.blank?
      return if proposal.project == project
      errors.add(:proposal, I18n.t("activerecord.errors.custom.cross_scope_reference",
        scope_name: Project.model_name.human))
    end

    def self.ransackable_attributes(auth_object = nil)
      [:description, :created_at, :updated_at]
    end

    def self.ransackable_associations(auth_object = nil)
      [:proposal, :project, :workflow, :current_stage, :documents]
    end
  end
end
