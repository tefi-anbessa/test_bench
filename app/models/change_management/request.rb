# frozen_string_literal: true
module ChangeManagement
  class Request < Base
    # === Mixins ===
    include PaperTrailHistory
    include WorkflowProgressable

    # === Constants ===
    # enum declarations
    enum :duration, Constants.change_management.request.duration.to_h

    # The code of the global Workflow this model uses - see
    # .workflow_candidates below. Unlike Proposal/Order, never offered on
    # a form - a Request only ever has this one workflow (or a project's
    # own clone of it), so it's assigned automatically (see
    # #set_default_workflow), not user-selected.
    STANDARD_WORKFLOW_CODE = "change_request_intake"

    # === Gem macros ===
    has_paper_trail

    # === Attributes ===
    # Lock CR number after creation
    attr_readonly :project_id, :serial

    # === Associations ===
    belongs_to :project
    has_one :proposal, class_name: "ChangeManagement::Proposal", dependent: :destroy

    # === Scopes ===

    # === Validations ===
    # Presence validation for required fields.
    validates :title, presence: true,
      length: { maximum: 255 }, uniqueness: { scope: :project_id }
    validates :reason, presence: true
    validates :summary, presence: true
    validates :duration, presence: true
    # Uniqueness validation for unique fields.
    validates :serial, uniqueness: { scope: :project_id }

    # === Callbacks ===
    around_create :set_request_number
    # prepend: true - must run before WorkflowProgressable's own
    # before_validation :set_initial_stage (registered when the concern
    # was included, earlier in this class body), which needs #workflow
    # already set to pick an initial stage.
    before_validation :set_default_workflow, prepend: true

    # === Class methods ===
    # self.swatch inherited from Base - no leaf-level override needed.

    # Mirrors Proposal/Order's own .workflow_candidates - the standard
    # global one, plus any clone a project has made of it.
    def self.workflow_candidates(project)
      standard = Workflow.find_by(code: STANDARD_WORKFLOW_CODE, project: nil)
      return Workflow.none if standard.nil?
      Workflow.where(id: standard.id).or(Workflow.where(project: project, cloned_from_id: standard.id))
    end

    # WorkflowProgressable's own macro (see its comment) - firing this
    # transition opens the new Proposal form instead of posting to
    # WorkflowTransitionActions#perform_transition.
    # ChangeManagement::Proposal#completes_parent_transition is the
    # other half - it advances this transition's stage once that
    # Proposal is actually saved.
    #
    # locale: explicit - Rails.application.routes.url_helpers has no
    # request/view context to merge ApplicationController's own
    # default_url_options (locale: I18n.locale) from, so without this
    # the optional :locale path segment goes unfilled and every
    # positional segment after it (project_id) shifts left and
    # resolves wrong.
    workflow_action "approve_to_proposal" do |request|
      Rails.application.routes.url_helpers.new_project_change_management_proposal_path(
        request.project, request_id: request.id, locale: I18n.locale)
    end

    # === Class methods - Queries ===
    # Provide SQL for ordering swatches in the navigator
    def self.navigator_order_sql
    <<~SQL.squish
      projects.code ASC,
      change_management_requests.serial ASC
    SQL
    end

    # === Public methods ===
    def label
      project.chain_label("CR", serial)
    end

    def long_label
      project.chain_label(project.long_label, label)
    end

    # === Private methods ===
    private
      # Prefers the project's own clone of the standard workflow if one
      # exists, falling back to the global standard - same preference
      # order as Proposal/Order's own .workflow_candidates, just resolved
      # automatically instead of offered as a form choice.
      def set_default_workflow
        return if workflow.present? || project.blank?
        self.workflow = self.class.workflow_candidates(project).where.not(project: nil).first ||
          self.class.workflow_candidates(project).where(project: nil).first
      end

      def set_request_number
        ChangeManagement::Request.transaction do
          # Lock existing records for this discipline/doc_type combination
          ChangeManagement::Request.where(project_id: project_id)
                  .lock
          
          # Now safely set serial number
          max_serial = ChangeManagement::Request.where(project_id: project_id)
                              .maximum(:serial) || 0
          self.serial = max_serial.to_i + 1
          # Continue with the create (yield runs the actual save)
          yield
        end
      end

      def self.ransackable_attributes(auth_object = nil)
        ["title", "reason", "summary", "duration", "created_at", "updated_at"]
      end

      def self.ransackable_associations(auth_object = nil)
        ["project", "workflow", "current_stage"]
      end
  end
end
