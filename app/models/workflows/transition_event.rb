# frozen_string_literal: true

# The audit record of one fired Workflows::Transition - who, when, and an
# optional comment (required when the transition demands one). This is
# the compliance history paper_trail doesn't provide: reasoning behind a
# change of stage, not just the change itself. Never destroyed once
# created - nothing in this app's compliance-facing history should
# disappear.
class Workflows::TransitionEvent < ApplicationRecord
  # === Mixins ===

  # === Constants ===

  # === Gem macros ===

  # === Attributes ===

  # === Associations ===
  belongs_to :transition, class_name: "Workflows::Transition"
  belongs_to :issuable, polymorphic: true
  belongs_to :user
  # restrict_with_error, not destroy - TransitionEvent itself is never
  # destroyed (see before_destroy below), but a data_snapshot is this
  # same kind of permanent compliance record and shouldn't disappear via
  # its parent either, even if that guard were ever relaxed.
  has_one :data_snapshot, dependent: :restrict_with_error

  # === Scopes ===

  # === Validations ===
  validate :transition_matches_current_stage
  validates :comment, presence: true, if: -> { transition&.comment_required? }

  # === Callbacks ===
  before_destroy { throw :abort }

  # === Class methods ===

  # === Public methods ===

  private

    # === Private methods ===

    # Defense in depth - the controller only ever offers transitions valid
    # from the issuable's current stage, but this holds regardless of call
    # path (e.g. a stale form resubmitted after the issuable has already
    # moved on).
    def transition_matches_current_stage
      return if transition.nil? || issuable.nil?
      return if transition.from_stage_id == issuable.current_stage_id
      errors.add(:transition, :invalid)
    end

    def self.ransackable_attributes(auth_object = nil)
      ["comment", "created_at"]
    end

    def self.ransackable_associations(auth_object = nil)
      ["transition", "issuable", "user"]
    end
end
