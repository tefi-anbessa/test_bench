# frozen_string_literal: true

# One node in a Workflow's graph. A stage defines its own outgoing
# transitions (see Workflows::Transition) - full graph flexibility is a
# deliberate choice over a simple forward/backward list, so e.g.
# "approving" can transition to more than one place.
#
# required_role names who's responsible for leaving this stage - every
# transition out of it shares that one decision-maker, rather than each
# transition separately naming a (possibly different) role. A stage
# with no outgoing transitions (e.g. a terminal "Approved" stage) has
# nobody left to authorize, so required_role is allowed to stay blank.
#
# required_role_scope says whether required_role names a discipline-
# scoped role or a project-scoped one (see Workflows::TransitionPolicy)
# - discipline_code (below) only ever applies when it's the former.
#
# discipline_code pins required_role to a specific standard discipline's
# role-holders, independent of whichever discipline the issuable itself
# belongs to - needed for a stage that isn't about the issuable's own
# discipline at all (e.g. a cross-discipline interface sign-off). Blank
# means "the issuable's own discipline" - see Workflows::TransitionPolicy.
#
# A *code* (config/constants/discipline.yml's registry, the same one
# Discipline.standard_options reads), not a belongs_to a real Discipline
# row - a Workflow isn't necessarily project-scoped (a standard/global
# one can apply to many projects), so pinning to one specific project's
# Discipline instance wouldn't make sense. #discipline_for resolves the
# code to a real Discipline only once a specific project is known.
class Workflows::Stage < ApplicationRecord
  # === Mixins ===

  # === Constants ===

  # === Gem macros ===

  # === Attributes ===
  # Which kind of role required_role names - a discipline-scoped one
  # (designer/approver/etc., resolved against the issuable's own
  # discipline - the original, still-default behavior) or a
  # project-scoped one (project_manager/project_admin/etc., resolved
  # against the issuable's project instead - see
  # Workflows::TransitionPolicy#perform?). Needed because the two scopes'
  # valid role lists overlap (data_controller is valid in both) and
  # aren't otherwise distinguishable from the role name alone.
  enum :required_role_scope, { discipline: "discipline", project: "project" }, default: "discipline", validate: true

  # === Associations ===
  belongs_to :workflow
  has_many :transitions, class_name: "Workflows::Transition", foreign_key: :from_stage_id, dependent: :destroy
  has_many :incoming_transitions, class_name: "Workflows::Transition", foreign_key: :to_stage_id, dependent: :restrict_with_error

  # === Scopes ===

  # === Validations ===
  validates :name, presence: true, length: { maximum: 50 }
  # allow_blank, not allow_nil - the form's optional selects submit "" for
  # their blank option, not nil, so allow_nil alone rejected leaving either
  # field unset from the UI (caught by a system test, not the model tests,
  # which only ever exercised an explicit nil via Ruby).
  validates :required_role, inclusion: {
    in: ->(record) { Role.valid_roles_for(record.project? ? Project : Discipline) }
  }, allow_blank: true
  validates :discipline_code, inclusion: { in: ->(_record) { Discipline.standard_options.keys.map(&:to_s) } },
     allow_blank: true
  validate :only_one_initial_stage_per_workflow

  # === Callbacks ===

  # === Class methods ===

  # === Public methods ===
  def label
    display_name
  end

  # See Workflow#display_name - same project-ownership gate, since a
  # stage's own workflow is what actually determines whether it's shared/
  # global catalog data or a project's own clone.
  def display_name
    return name if code.blank? || workflow.nil? || workflow.project_id.present?
    I18n.t("workflow.stage.name.#{code}", default: name)
  end

  # A stage with no outgoing transitions is the end of its workflow's
  # graph - nobody left to authorize (see required_role above), and
  # nowhere left for an issuable sitting here to go.
  def terminal?
    transitions.none?
  end

  # Resolves discipline_code to project's own real Discipline, if it has
  # one with that code (a project may have excluded a standard discipline
  # at creation - see Discipline.create_selected_for_project). Returns nil
  # when discipline_code is blank, project is nil, or no match exists -
  # callers fall back to the issuable's own discipline in that case (see
  # Workflows::TransitionPolicy#perform?).
  def discipline_for(project)
    return nil if discipline_code.blank? || project.nil?
    project.disciplines.find_by(code: discipline_code)
  end

  private

    # === Private methods ===

    # Every workflow needs exactly one unambiguous starting point for a
    # new issuable - see Issue#set_initial_stage.
    def only_one_initial_stage_per_workflow
      return unless initial?
      return if workflow.nil?
      others = workflow.stages.where(initial: true).where.not(id: id)
      errors.add(:initial, :taken) if others.exists?
    end

    def self.ransackable_attributes(auth_object = nil)
      ["name", "position", "initial", "required_role", "discipline_code"]
    end

    def self.ransackable_associations(auth_object = nil)
      ["workflow", "transitions"]
    end
end
