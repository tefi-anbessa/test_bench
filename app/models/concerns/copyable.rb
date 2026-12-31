# Builds the attribute hash for a new record copied from an existing
# source of the same class - see docs/ROLES_AND_PERMISSIONS.md's #copy
# convention and TagablesController/Copyable (the controller concern) for
# how this is used. Not an ActiveSupport::Concern - called directly as
# Copyable.attributes_for_copy, never included into a model.
#
# When source's class defines IMPORTABLE_ATTRIBUTES (the same whitelist
# Import::Base's own permitted_attributes uses - see e.g. CableType),
# that's used as the copy whitelist too, one source of truth for "which
# attributes are safe to carry across a boundary" rather than a second,
# separately-maintained list. A class with no such constant falls back to
# the primary key/timestamps/exclude_fk blacklist below - every other
# attribute, including ones a uniqueness validation might reject, is
# copied as-is and left to the destination's own normal validation on
# save, rather than guessed at here.
#
# Polymorphic belongs_to columns (<name>_id/<name>_type) are never copied,
# whitelist or not: they point at one specific record, with no equivalent
# to resolve in the destination, so the copy is left with them unset.
module Copyable
  def self.attributes_for_copy(source, exclude_fk: nil)
    excluded = %w[id created_at updated_at] + [exclude_fk].compact.map(&:to_s) +
      polymorphic_columns_for(source.class)
    if source.class.const_defined?(:IMPORTABLE_ATTRIBUTES)
      source.attributes.slice(*source.class::IMPORTABLE_ATTRIBUTES.map(&:to_s)).except(*excluded)
    else
      source.attributes.except(*excluded)
    end
  end

  def self.polymorphic_columns_for(klass)
    klass.reflect_on_all_associations(:belongs_to).select(&:polymorphic?).flat_map do |assoc|
      [assoc.foreign_key.to_s, assoc.foreign_type.to_s]
    end
  end

  # A copyable record can also hold a *catalog-reference* FK - a
  # belongs_to to a different, also discipline-scoped model (e.g.
  # Cable#cable_type) - that #attributes_for_copy above would otherwise
  # carry across verbatim. The source id names a row in the *source*
  # discipline's own catalog, which is meaningless (or actively wrong)
  # once the destination discipline differs. Detected by reflection
  # rather than requiring every model to declare its own catalog FKs by
  # hand - any belongs_to whose target class itself has a discipline_id
  # column is treated as a catalog reference. Polymorphic associations
  # (e.g. Cable#from/#to) are excluded - their target isn't a catalog
  # entry at all, just some other specific tagable instance, with no
  # "equivalent in the destination" to resolve by spec-matching.
  def self.catalog_references_for(klass)
    klass.reflect_on_all_associations(:belongs_to).reject(&:polymorphic?).select do |assoc|
      assoc.klass.column_names.include?("discipline_id")
    end
  end

  # Matches a source catalog record against its equivalent in the
  # destination discipline by comparing every attribute except
  # id/timestamps/discipline_id and whatever the class's own
  # copy_match_excluded_attributes adds (e.g. CableType excludes :code/
  # :spec_summary - both per-discipline generated, never portable
  # identity). Returns nil - deliberately, not a guess or an auto-create -
  # when no equivalent exists yet in the destination discipline.
  def self.find_catalog_match(source_record, destination_discipline)
    klass = source_record.class
    excluded = %w[id created_at updated_at discipline_id] +
      (klass.respond_to?(:copy_match_excluded_attributes) ? klass.copy_match_excluded_attributes.map(&:to_s) : [])
    klass.where(discipline: destination_discipline).find_by(source_record.attributes.except(*excluded))
  end

  # { foreign_key => matched_id_or_nil }, one entry per catalog reference
  # on source's class (see .catalog_references_for). A nil result is
  # deliberate - the caller's own subsequent save then fails the model's
  # ordinary presence validation, the same "let validation speak for
  # itself" decision already made for unique-field collisions, rather
  # than this helper raising or guessing at a replacement.
  def self.resolve_catalog_references(source, destination_discipline)
    catalog_references_for(source.class).each_with_object({}) do |assoc, resolved|
      referenced = source.public_send(assoc.name)
      resolved[assoc.foreign_key] = referenced && find_catalog_match(referenced, destination_discipline)&.id
    end
  end
end
