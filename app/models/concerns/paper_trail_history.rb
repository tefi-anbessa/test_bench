module PaperTrailHistory
  extend ActiveSupport::Concern

  # Oldest-first list for the versions partial.
  def version_history
    versions.order(:id)
  end

  # This record's state immediately AFTER `version` was applied - the
  # opposite of PaperTrail's own #reify, which holds the state immediately
  # before (see versions.object's own semantics). Only ever called on a
  # record that still exists, so "no newer version" always just means
  # "this is the live state" - there's no destroy case to handle here.
  def snapshot_as_of(version)
    next_version = versions.where("id > ?", version.id).order(:id).first
    return self unless next_version
    # dup: true - without it, reify writes every historical attribute onto
    # the actual persisted live record (PaperTrail's own default: reuse
    # version.item rather than build a fresh instance), which raises
    # ActiveRecord::ReadonlyAttributeError on any attr_readonly column
    # (e.g. Tag#discipline_id) the instant it's assigned, whether or not
    # the value actually changed. dup: true builds a fresh, unpersisted
    # instance instead - readonly-attribute protection only ever applies
    # to a persisted record, and the instance still carries the original
    # row's real id (confirmed: reify preserves it even though
    # persisted? is false), so routes/associations resolve the same.
    next_version.reify(dup: true)
  end
end
