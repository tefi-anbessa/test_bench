# Mixed into a model's own controller to add two plain actions,
# `show_version`/`restore_version`, for the "version history" show-view
# section (see app/models/concerns/paper_trail_history.rb and
# app/views/shared/_versions.html.erb). Modeled on Importable's
# override-point style - see app/controllers/concerns/importable.rb.
module Versionable
  extend ActiveSupport::Concern

  # GET - render the ordinary show template, with the resource swapped for
  # a read-only historical snapshot (see PaperTrailHistory#snapshot_as_of).
  def show_version
    authorize authorization_record, :history?
    record = versioned_record
    version = record.versions.find(params[:version_id])
    snapshot = historical_snapshot(record, version)
    return unless snapshot
    instance_variable_set(resource_var_name, snapshot)
    # snapshot_as_of returns the live record itself (the very same object,
    # not an equal-attributes copy) when `version` is the most recent one -
    # nothing happened after it, so there's nothing historical to show.
    # Leaving @historical_version unset here makes every show template
    # render exactly as #show would (no banner, ordinary edit/destroy
    # buttons), with no per-view change needed.
    @historical_version = version unless snapshot.equal?(record)
    @versions = record.version_history
    # Every show template's previous/next buttons read @neighbours[0]/[1] -
    # only the live #show action computes a real Navigator for this, and
    # "previous/next historical version" isn't a concept this feature
    # supports - render both as the already-established "no neighbour"
    # state (nav_button renders disabled when record is nil) rather than
    # leaving @neighbours unset and raising.
    @neighbours = [nil, nil]
    set_theme_for_history
    additional_history_setup
    render_version_snapshot
  end

  # POST - write the historical snapshot's attributes back onto the live
  # record, which (being an ordinary #update) creates a fresh version of
  # its own - the restore itself becomes a new, visible history entry.
  def restore_version
    authorize authorization_record, :restore?
    record = versioned_record
    version = record.versions.find(params[:version_id])
    snapshot = historical_snapshot(record, version)
    return unless snapshot
    model_name = t("activerecord.models.#{record.model_name.i18n_key}.one")
    if record.update(restorable_attributes(snapshot))
      flash[:success] = t("flash.restore.notice", resource_name: model_name)
    else
      flash[:alert] = t("flash.restore.alert", resource_name: model_name.downcase)
    end
    redirect_to redirect_path_after_restore(record)
  end

  private

  # A version recorded before a column was removed/renamed out from under
  # it (e.g. Tag#location: a plain string column until commit b84deaf,
  # replaced by a same-named belongs_to) can't be replayed onto the
  # current class - PaperTrail's reifier falls back to calling the
  # current class's same-named setter (reifier.rb#reify_attribute), which
  # here is now an association setter that rejects the old string value.
  # Redirect with a flash instead of letting that 500.
  def historical_snapshot(record, version)
    record.snapshot_as_of(version)
  rescue ActiveRecord::AssociationTypeMismatch
    redirect_to redirect_path_after_restore(record), alert: t("flash.history.unavailable")
    nil
  end

  # Required override - no fixed ivar name across the controllers this is
  # mixed into (@resource vs @project vs @tagable, etc).
  def versioned_record
    raise NotImplementedError, "#{self.class} must define #versioned_record"
  end

  # The object `authorize` is called against. Defaults to the record
  # itself; TagablesController overrides this to @tag, since tagable
  # authorization always runs through TagPolicy (same as its own #show).
  def authorization_record
    versioned_record
  end

  # Columns actually written back by restore. Excludes the record's own
  # attr_readonly columns (e.g. Tag#discipline_id) in addition to id/
  # timestamps - Rails raises ReadonlyAttributeError on an #update that
  # even attempts to assign one, whether or not the value actually
  # differs. Override to scope this down further where the model's own
  # update already excludes columns from its form (see UsersController).
  def restorable_attributes(snapshot)
    excluded = %w[id created_at updated_at] + versioned_record.class.readonly_attributes.to_a
    snapshot.attributes.except(*excluded)
  end

  # tagable_or_record_path is a VIEW helper (app/helpers/navigation_helper.rb),
  # not available on the controller instance itself - this is the
  # controller-side equivalent. Defaults to the record itself, which
  # resolves correctly via Rails' ordinary polymorphic routing for every
  # controller except TagablesController, which overrides this to
  # tag_tagable_path(@tag) (already known directly, no need to re-derive
  # the tagable-vs-plain-record branching tagable_or_record_path exists
  # for).
  def redirect_path_after_restore(record)
    record
  end

  # Override when the host doesn't render from its own default view path
  # (mirrors Importable#render_import_form's own override point).
  def render_version_snapshot(status: nil)
    render(**{ action: :show, status: status }.compact)
  end

  # Every show template reads @swatch - calls the host's own #set_swatch
  # by default, rather than relying on each controller's before_action
  # scoping to happen to cover this new action too. Override where
  # #set_swatch means something else entirely (see SwatchesController,
  # where it's how the live @swatch RECORD gets loaded - the
  # instance_variable_set above already covers its dual role as its own
  # render theme, so there's nothing further to do there).
  def set_theme_for_history
    set_swatch
  end

  # Override where the live #show action does more setup than
  # authorize/instance_variable_set/@neighbours/@versions/set_swatch
  # before rendering (e.g. DisciplinesController#setup_dashboard) - the
  # historical snapshot view is the same template, so it needs the same
  # extra ivars.
  def additional_history_setup
  end
end
