# Builds the attribute hash for a new record copied from an existing
# source of the same class - see docs/ROLES_AND_PERMISSIONS.md's #copy
# convention and TagablesController/Copyable (the controller concern) for
# how this is used. Not an ActiveSupport::Concern - called directly as
# Copyable.attributes_for_copy, never included into a model.
#
# Deliberately excludes only the primary key, timestamps, and the one
# structural foreign key (if any) that ties the source to its own current
# containment - every other attribute, including ones a uniqueness
# validation might reject, is copied as-is and left to the destination's
# own normal validation on save, rather than guessed at here.
module Copyable
  def self.attributes_for_copy(source, exclude_fk: nil)
    excluded = %w[id created_at updated_at] + [exclude_fk].compact.map(&:to_s)
    source.attributes.except(*excluded)
  end
end
