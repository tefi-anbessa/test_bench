# frozen_string_literal: true
module ChangeManagement
  class Proposal < Base
  # === Mixins ===
    include WorkflowProgressable

  # === Constants ===
    # Fixed single nesting - see NestedResourcesController#nesting.
    NESTED_SCOPES = %i[project].freeze
    # enum declarations

  # === Gem macros ===
    has_paper_trail

  # === Attributes ===
    # project is set automatically at build time (NestedResourcesController
    # builds via current_project.change_management_proposals.build, same
    # as every other :project-nested resource) - never independently
    # chosen, so it's locked alongside the other foundational references.
    # Changing any of these after the fact would leave this proposal's own
    # workflow progression (and any affected-documents list already built
    # up) attached to the wrong context.
    attr_readonly :project_id, :request_id, :discipline_id

  # === Associations ===
    belongs_to :project
    belongs_to :request, class_name: "ChangeManagement::Request"
    belongs_to :discipline
    has_one :order, class_name: "ChangeManagement::Order", dependent: :destroy
    has_many :proposal_documents, class_name: "ChangeManagement::ProposalDocument", dependent: :destroy
    has_many :documents, through: :proposal_documents
    has_many_attached :files

  # === Scopes ===

  # === Validations ===
    # Presence validation for required fields.
    validates :request, presence: true
    validates :discipline, presence: true

    # Uniqueness validation for unique fields.
    validates :request, uniqueness: true

    # Defensive - the request offered on the form is already scoped to
    # the current project (policy_scope(Request) in
    # ProposalsController#setup_additional_form_data), so this should
    # never actually fire; guards against direct param tampering anyway,
    # same idiom as Cable's discipline_mismatch check.
    validate :request_belongs_to_own_project

  # === Callbacks ===

  # === Class methods ===
    # The code of the global Workflow this model's new/edit form offers
    # by default (see db/seeds/change_management.rb) - a project may
    # also clone it into its own customized copy (see .workflow_candidates
    # below), exactly as already supported for Document workflows.
    STANDARD_WORKFLOW_CODE = "change_proposal_review"

    # Selectable workflows for a new/edit form in the given project - the
    # standard global one, plus any clone that project has made of it.
    # Mirrors Issue#workflow_override_candidates' shape; simpler here
    # since there's no compliance_strategy_step-derived default to
    # resolve against - #workflow is the only workflow there is.
    def self.workflow_candidates(project)
      standard = Workflow.find_by(code: STANDARD_WORKFLOW_CODE, project: nil)
      return Workflow.none if standard.nil?
      Workflow.where(id: standard.id).or(Workflow.where(project: project, cloned_from_id: standard.id))
    end

  # === Class methods - Queries ===
    # Provide SQL for ordering records in the navigator
    def self.navigator_order_sql
      "change_management_proposals.created_at ASC"
    end

  # === Public methods ===
    def label
      "CP #{id}"
    end

    def long_label
      "CP #{project.label}-#{id}"
    end

  # === Private methods ===
    private

    def request_belongs_to_own_project
      return if request.blank? || project.blank?
      return if request.project == project
      errors.add(:request, I18n.t("activerecord.errors.custom.cross_scope_reference",
        scope_name: Project.model_name.human))
    end

    def self.ransackable_attributes(auth_object = nil)
      [:description, :cost_benefit_analysis, :risk_assessment, :engineering_design, :created_at, :updated_at]
    end

    def self.ransackable_associations(auth_object = nil)
      [:request, :discipline, :project, :workflow, :current_stage, :documents]
    end
  end
end
