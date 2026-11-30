# frozen_string_literal: true

# Self-referential parent/child tree behavior for any model that needs it
# (Tag, Location, ...). A record's parent must come from the same
# "hierarchy scope" (e.g. the same project) and can't create a cycle - the
# including model only needs to say what that scope is, by overriding
# #hierarchy_scope.
module Hierarchical
  extend ActiveSupport::Concern

  included do
    belongs_to :parent, class_name: name, optional: true
    has_many :children, class_name: name, foreign_key: "parent_id", inverse_of: :parent,
      dependent: :nullify

    validate :prevent_circular_reference
    validate :prevent_cross_scope_reference
  end

  def root?
    parent_id.nil?
  end

  def leaf?
    children.empty?
  end

  def depth
    return 0 if root?
    1 + parent.depth
  end

  def ancestor_ids
    return [] if root?
    current = parent
    found = Set.new
    while current && !found.include?(current.id)
      found.add(current.id)
      current = current.parent
    end
    found.to_a
  end

  def ancestors
    self.class.where(id: ancestor_ids)
  end

  def descendant_ids
    return [] if leaf? || new_record?
    queue = children.to_a
    found = Set.new

    while queue.any?
      node = queue.shift
      next if found.include?(node.id)

      found.add(node.id)
      queue.concat(node.children)
    end
    found.to_a
  end

  # Returns all records from the provided scope that could validly be set as
  # this record's parent - excludes itself and its own descendants, since
  # either would create a cycle. Use for a parent selector.
  def prospective_parents(scope)
    return scope if new_record?
    scope.where.not(id: descendant_ids + [id])
  end

  protected

    # The record that defines "the same hierarchy" for this model - e.g. the
    # project a Location belongs to directly, or the project a Tag reaches
    # through its discipline. Called on both self and a prospective parent,
    # so it needs to stay protected (not private) rather than public.
    def hierarchy_scope
      raise NotImplementedError, "#{self.class} must implement #hierarchy_scope"
    end

  private

    def prevent_circular_reference
      return unless parent

      if parent == self
        errors.add(:parent, I18n.t("activerecord.errors.custom.self_reference"))
      elsif id && parent.ancestor_ids.include?(id)
        errors.add(:parent, I18n.t("activerecord.errors.custom.circular_reference"))
      end
    end

    def prevent_cross_scope_reference
      return unless parent
      return if parent.hierarchy_scope == hierarchy_scope

      errors.add(:parent, I18n.t("activerecord.errors.custom.cross_scope_reference",
        scope_name: hierarchy_scope.model_name.human))
    end
end
