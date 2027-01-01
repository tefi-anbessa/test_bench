class TagablesController < ApplicationController
    include Importable
    include ExportableResource
    include Versionable

    before_action :authenticate_user!
    before_action :require_project!, only: [:new, :create, :edit, :update, :import, :create_import]
    before_action :set_tagable, only: [:show, :edit, :update, :destroy, :show_version, :restore_version]
    # import/create_import (see app/controllers/concerns/importable.rb) need
    # @discipline/@type resolved the same way index does - set_discipline/
    # set_type aren't before_actions elsewhere in this controller (index/new/
    # create call them directly instead), so these are dedicated
    # registrations, not extensions of an existing one.
    before_action :set_discipline, :set_type, :set_swatch, only: [:import, :create_import, :copy, :create_copies, :export]

    # Main abstracted methods
    # GET /index - abstracted index action with proper authorization
    # This method will set the resources instance variable (e.g., @motors, @switchboards)
    # in accordance with the policy scope for the resource, ransack seach params, and pagy.
    def index
      set_discipline
      set_type
      authorize Tag
      @scope = discipline_tagables
      @q = @scope.ransack(tag_search_params)
      result = @q.result.includes(tag: { discipline: :project, parent: {} })
      # Most tagable types (all but Cable) have an electrical_demand - preload
      # it where it exists, so each row's demand link doesn't issue its own
      # query (see Electrical::Demandable, app/views/electrical/demands/_index_link.html.erb).
      result = result.includes(:electrical_demand) if @resource_class.reflect_on_association(:electrical_demand)
      @pagy, @resources = pagy(result)
      # Separate resources with tags from orphans (resources without tags)
      @resources, @orphans = @resources.partition(&:tag)
      instance_variable_set(resources_var_name, @resources)
      # Find any tags that have tagable_type for this resource but do not have valid tagable.
      @link_errors = policy_scope(Tag).select { |tag| tag.tagable_type == @resource_class.name && tag.tagable.nil? }
      # Separate incomplete links (no tagable_id) from broken links (has tagable_id but missing resource)
      @link_incomplete, @link_broken = @link_errors.partition { |tag| tag.tagable_id.nil? }
      # This index is always scoped to a single discipline, so one probe tag
      # (built, not persisted) is enough to compute permissions for every row -
      # see ApplicationController#permissions_by_group.
      @permissions = permissions_by_group(@discipline.id => @discipline.tags.build)
      @children_counts = counts_by(Tag, :parent_id, @resources.map { |r| r.tag.id })
      # Switchboards' row shows how many circuits it has - batch that too,
      # rather than a COUNT(*) per row (see electrical/switchboards/_row.html.erb).
      if @resource_class == Electrical::Switchboard
        @circuit_counts = counts_by(Electrical::Circuit, :electrical_switchboard_id, @resources.map(&:id))
      end
      set_swatch
      render template: "#{@resource_class.model_name.collection}/index"
    end

    # GET /tag_tagables
    def show
      authorize @tag
      instance_variable_set(resource_var_name, @tagable)
      @neighbours = Navigator.new(scope: @scope, record: @tagable).neighbours
      @versions = @tagable.version_history
      set_swatch
      render template: "#{@resource_class.model_name.collection}/show"
    end

    # GET    (/:locale)/tags/:tag_id/tagable/new or
    # GET    (/:locale)/disciplines/:discipline_id/tagable/new
    def new
      # set_variables_from_params looks for a tag_id in the params.
      # If a valid tag id is found with a valid tagable_type, the action builds a new tagable on the existing tag for the form, using the tag's tagable_type.
      # If no tag_id in params, discipline_id and tagable_type are required, and set_form_parent builds a new tag on the discipline.
      set_variables_from_params
      authorize @tag
      @tagable = @tag.build_tagable
      copy_from_source_tagable if params[:copy_from_tag_id].present?
      # From resource class, extend the controller with model specific requirements
      extend_tagable
      setup_form
      render template: "#{@resource_class.model_name.collection}/new"
    end

  # POST   (/:locale)/tags/:tag_id/tagable or
  # POST   (/:locale)/disciplines/:discipline_id/tagable
    def create
      # set_variables_from_params looks for a tag_id in the params.
      # If a valid tag id is found, it is used as the parent, and the tagable type sets the resource_class. 
      # If there is no tag_id in params, discipline_id and tagable_type params are expected.
      # Parent is set to the discipline, and the type sets the resource class.
      set_variables_from_params
      # From resource class, extend the controller with model specific requirements including safe params
      extend_tagable
      # The resource params must be nested under the key for the type resolved from
      # the tag (or the tagable_type param). A mismatch means a confused or injected
      # request, so trap it as a conflict rather than a bare 400 from require().
      require_matching_tagable_params!
      begin
        if @parent.is_a?(Discipline)
          @tag.assign_attributes(tag_params.merge(tagable_type: @type))
        end
        @tagable = @resource_class.new(tagable_params)

      rescue ArgumentError => _
        # Handle invalid enum values as a conflict
        raise ApplicationController::ConflictError, :invalid_enum
      end
      # Tag permissions apply to tagable
      authorize @tag

      unless @tag.valid?
        flash.now[:alert] = t("flash.create.alert",
                            resource_name: t("activerecord.models.tag.one").downcase)
        failed_to_save
        return
      end

      unless @tagable.valid?
        flash.now[:alert] = t('flash.create.alert',
          resource_name: @tagable.model_name.human(count: 1).downcase)
        failed_to_save
        return
      end
      @tag.tagable = @tagable
      if save_past_dud_keys(@tag) { @tag.tagable = @tagable }
        message = @parent.is_a?(Tag) ?
          t('flash.tagables.assigned_to', resource_name: t("activerecord.models.#{@resource_class.model_name.i18n_key}.one"), tag: @tag.label) :
          t('flash.tagables.created_and_assigned', resource_name: t("activerecord.models.#{@resource_class.model_name.i18n_key}.one"), tag: @tag.label)
        # Flash is an array so that after_create_hook can add its own messages
        flash[:success] = [message]
        after_create_hook(@tagable)
        redirect_to tag_tagable_path(@tag)
      else
        # Fallback protection in case something else is wrong
        flash.now[:alert] = t('flash.create.alert', 
          resource_name: @tagable.model_name.human(count: 1).downcase)
        failed_to_save
        return
      end
    end

    # GET    (/:locale)/tags/:tag_id/tagable/edit
    def edit
      authorize @tag
      # From resource class, extend the controller with model specific requirements
      extend_tagable
      setup_form
      render template: "#{@resource_class.model_name.collection}/edit"
    end

    # PATCH  (/:locale)/tags/:tag_id/tagable
    def update
      authorize @tag
      # Introduce model specific requirements including safe params
      extend_tagable
      require_matching_tagable_params!
      # Catch enum validation errors
      begin
        @tagable.assign_attributes(tagable_params)
      rescue ArgumentError => _
        # Handle invalid enum values as a conflict
        raise ApplicationController::ConflictError, :invalid_enum
      end
      
      if @tagable.save
        # Flash is an array to allow after_update_hook to add its own messages
        flash[:success] = [t("flash.update.notice", 
          resource_name: t("activerecord.models.#{@resource_class.model_name.i18n_key}.one"))]
        after_update_hook(@tagable)
        redirect_to tag_tagable_path(@tag)
      else
        # Fallback protection in case something else is wrong
        flash.now[:alert] = t('flash.update.alert', 
          resource_name: @tagable.model_name.human(count: 1).downcase)
        failed_to_save
        return
      end
    end

    # GET /copy - bulk copy from another project. With no source_discipline_id
    # param, renders a project/discipline picker; with one, renders the
    # candidate list (every tag of @type in that discipline) with checkboxes.
    def copy
      authorize @discipline.tags.build(tagable_type: @type), :copy?
      if params[:source_discipline_id].present?
        setup_copy_candidates
      else
        setup_copy_picker
      end
      render template: "tagables/copy"
    end

    # POST /copy - create a fresh tag + tagable in @discipline for each
    # selected source tag, copying the source tagable's attributes.
    def create_copies
      authorize @discipline.tags.build(tagable_type: @type), :copy?
      source_discipline = Discipline.find_by(id: params[:source_discipline_id])
      raise ApplicationController::ConflictError, :out_of_scope if source_discipline.nil?
      successes, failures = copy_selected_tagables(source_discipline)
      flash[:success] = [t('flash.tagables.copies_created', count: successes,
        resource_name: t("activerecord.models.#{@resource_class.model_name.i18n_key}", count: successes))] if successes > 0
      flash[:alert] = t('flash.tagables.copies_failed', count: failures,
        resource_name: t("activerecord.models.#{@resource_class.model_name.i18n_key}", count: failures)) if failures > 0
      redirect_to discipline_tagables_path(@discipline, tagable_type: @type)
    end

    # DELETE /:id - abstracted destroy action
    def destroy
      authorize @tag
      type = @tag.tagable_type
      if @tagable.destroy
        flash[:success] = t('flash.destroy.notice',
                          resource_name: t("activerecord.models.#{@resource_class.model_name.i18n_key}.one"))
        redirect_to discipline_tagables_path(@discipline, tagable_type: type), 
                    status: :see_other
      else
        flash.now[:alert] = t("flash.destroy.alert",
                            resource_name: t("activerecord.models.#{@resource_class.model_name.i18n_key}.one").downcase)
        failed_to_save
      end
    end

  private

    def versioned_record
      @tagable
    end

    # Tagable authorization always runs through TagPolicy - same as #show
    # above, which authorizes @tag, never @tagable itself.
    def authorization_record
      @tag
    end

    def render_version_snapshot(status: nil)
      render(**{ template: "#{@resource_class.model_name.collection}/show", status: status }.compact)
    end

    def redirect_path_after_restore(record)
      tag_tagable_path(@tag)
    end

    def set_tagable
      @tag = policy_scope(Tag).find_by(id: params[:tag_id])
      raise ApplicationController::ConflictError, :out_of_scope if @tag.nil?
      raise ApplicationController::ConflictError, :out_of_scope if @tag.tagable.nil?
      raise ApplicationController::ConflictError, :invalid_type unless @tag.tagable_type.in?(Tag.safe_tagable_types)
      @tagable = @tag.tagable
      @discipline = @tag.discipline
      @parent = @tag
      @type = @tag.tagable_type
      @resource_class = @type.classify.safe_constantize
      @scope = tagable_scope(@resource_class).joins(tag: { discipline: :project })
    end

    # For new action
    def set_variables_from_params
      if params[:tag_id].present?
        # Handle case when linking to existing tag
        set_tag
        @type = @tag.tagable_type
        @resource_class = @tag.tagable_type.classify.safe_constantize
        @parent = @tag
        @discipline = @tag.discipline
      else
        # New tag and resource
        set_discipline
        @parent = @discipline
        set_type
        @tag = @discipline.tags.build(tagable_type: @type)
      end
    end

    def set_tag
      @tag = policy_scope(Tag).find_by(id: params[:tag_id])
      raise ApplicationController::ConflictError, :out_of_scope if @tag.nil?
      raise ApplicationController::ConflictError, :tag_already_assigned if @tag.tagable.present?
      raise ApplicationController::ConflictError, :invalid_type unless @tag.tagable_type.in?(Tag.safe_tagable_types)
    end

    # #new's optional copy_from_tag_id param - pulls an existing
    # tagable's attributes into @tagable as a starting point.
    # policy_scope(Tag) alone won't find a cross-project source - falls
    # back to a plain Tag.find_by since #copy_from? itself re-validates
    # access, the same way #import?'s own class-branch already reasons
    # about access outside the normal scope.
    def copy_from_source_tagable
      source_tag = policy_scope(Tag).find_by(id: params[:copy_from_tag_id]) ||
        Tag.find_by(id: params[:copy_from_tag_id])
      raise ApplicationController::ConflictError, :out_of_scope if source_tag.nil?
      raise ApplicationController::ConflictError, :tagable_type_mismatch unless source_tag.tagable_type == @type
      raise ApplicationController::ConflictError, :out_of_scope if source_tag.tagable.nil?
      authorize source_tag, :copy_from?
      @tagable.assign_attributes(Copyable.attributes_for_copy(source_tag.tagable))
      # Re-resolves any catalog-reference FK (e.g. Cable#cable_type_id)
      # against @discipline's own catalog rather than leaving the source
      # discipline's id in place - see Copyable.resolve_catalog_references.
      @tagable.assign_attributes(Copyable.resolve_catalog_references(source_tag.tagable, @discipline))
    end

    # #copy's project/discipline picker step - every project other than the
    # destination's own, since copying from a discipline within the SAME
    # project has no reason to use the bulk flow (the single-copy button on
    # each record's own show page already covers that).
    def setup_copy_picker
      @source_projects = policy_scope(Project).where.not(id: @discipline.project_id)
    end

    # #copy's candidate-list step. policy_scope(Tag) can't reach a foreign
    # project's tags (it's always current_project-scoped - see
    # DisciplineResourcePolicy::Scope), so this queries directly once
    # #copy_from? has authorized browsing the chosen source discipline at
    # all - same coarse, once-per-discipline check #index already uses for
    # its own row permissions (see ApplicationController#permissions_by_group),
    # since #copy_from? depends only on the source discipline's project, not
    # on any individual tag.
    def setup_copy_candidates
      @source_discipline = Discipline.find_by(id: params[:source_discipline_id])
      raise ApplicationController::ConflictError, :out_of_scope if @source_discipline.nil?
      authorize @source_discipline.tags.build(tagable_type: @type), :copy_from?
      @candidates = Tag.where(discipline: @source_discipline, tagable_type: @type).where.not(tagable_id: nil)
    end

    # #create_copies's per-row commit. Builds a fresh tag on @discipline for
    # each selected source tag. Unlike single-copy (where the user still
    # fills in the new tag's own fields by hand on the form), bulk copy has
    # no per-row form step, so there's no other source for a tag number -
    # prefix/serial/suffix carry over as-is, same tag number as the
    # source, in a new discipline/project. A collision with an existing tag
    # there is exactly the kind of validation error the single-copy
    # unique-field decision already accepted living with, not a new
    # mechanism. location_id/parent_id are left unset instead of copied -
    # both are structural within a project, so a source project's row ids
    # would be meaningless (or wrong) in the destination.
    # Re-authorizes each source tag individually (not just the discipline
    # once, the way #copy above does for rendering the list) as a defence
    # against a tampered id list.
    def copy_selected_tagables(source_discipline)
      successes = 0
      failures = 0
      Array(params[:tag_ids]).each do |source_tag_id|
        source_tag = Tag.find_by(id: source_tag_id, discipline: source_discipline, tagable_type: @type)
        next if source_tag.nil? || source_tag.tagable.nil?
        authorize source_tag, :copy_from?
        new_tag = @discipline.tags.build(
          tagable_type: @type,
          prefix: source_tag.prefix,
          serial: source_tag.serial,
          suffix: source_tag.suffix,
          stage: source_tag.stage,
          service: source_tag.service,
          notes: source_tag.notes
        )
        new_tagable = @resource_class.new(tagable_attrs_for_copy(source_tag.tagable))
        if new_tag.valid? && new_tagable.valid?
          new_tag.tagable = new_tagable
          begin
            save_past_dud_keys(new_tag) { new_tag.tagable = new_tagable } ? successes += 1 : failures += 1
          rescue ActiveRecord::RecordNotUnique => e
            # One row's DB-level collision shouldn't abort the whole
            # batch - count it as a failure and keep going, the same as
            # an ordinary validation failure a few lines up.
            Rails.logger.error(
              "Bulk copy giving up on #{@resource_class.name} after repeated " \
              "DB-level collisions - #{describe_record_not_unique(e)}"
            )
            failures += 1
          end
        else
          failures += 1
        end
      end
      [successes, failures]
    end

    # Some tagable types (e.g. Cable) resolve their own #discipline
    # indirectly, through an association that isn't set until the record
    # is actually attached to a tag (see Cable#creation_discipline) - a
    # bare, not-yet-attached instance can't validate a discipline-scoped
    # foreign key (e.g. Cable#cable_type_id) against the right discipline
    # without it. CableExtension#tagable_params already supplies this for
    # the ordinary create path; bulk copy builds the tagable directly, so
    # it needs to do the same. Copyable.resolve_catalog_references
    # separately re-resolves the FK itself against @discipline's own
    # catalog, rather than leaving the source discipline's id in place.
    def tagable_attrs_for_copy(source_tagable)
      attrs = Copyable.attributes_for_copy(source_tagable)
      attrs.merge!(Copyable.resolve_catalog_references(source_tagable, @discipline))
      attrs[:creation_discipline] = @discipline if @resource_class.method_defined?(:creation_discipline=)
      attrs
    end

    # A *_full_tag_cont filter (Cable from/to) is typed in the project's tag
    # presentation, not the stored full_tag, so it becomes a match against
    # Tag.full_tag_search_patterns. The view shows the term as typed, from
    # params - see cables/index.
    def tag_search_params
      return params[:q] if params[:q].blank?
      query = params[:q].to_unsafe_h
      query.keys.grep(/_full_tag_cont\z/).each do |key|
        term = query.delete(key)
        next if term.blank?
        query["#{key.delete_suffix('_cont')}_matches_any"] = Tag.full_tag_search_patterns(term)
      end
      query
    end

    # @discipline's tagables of @resource_class - the index's scope before its
    # search, and an export's. The inner join on tag leaves out orphans
    # (tagables with no tag).
    def discipline_tagables
      tagable_scope(@resource_class)
        .joins(:tag)
        .where(tags: { discipline_id: @discipline.id })
    end

    def set_discipline
      raise ApplicationController::ConflictError, :missing_param unless params[:discipline_id].present?
      @discipline = policy_scope(Discipline).find_by(id: params[:discipline_id])
      raise ApplicationController::ConflictError, :out_of_scope if @discipline.nil?
    end

    def set_type
      @type = params[:tagable_type]
      raise ApplicationController::ConflictError, :missing_param unless @type.present?
      raise ApplicationController::ConflictError, :invalid_type unless @type.in?(Tag.safe_tagable_types)
      @resource_class = @type.classify.safe_constantize
    end

    # Confirm the request carries resource params under the key that matches the
    # tagable type. @resource_class is always a safe_tagable_types member by this
    # point, so a missing key is an anomalous request, not user error.
    def require_matching_tagable_params!
      return if params[@resource_class.model_name.param_key].present?
      raise ApplicationController::ConflictError, :tagable_type_mismatch
    end

    def set_swatch
      # A bare/core-shared tagable type (e.g. Cable) has no module of its
      # own, so no module-default swatch either - skip straight past that
      # fallback tier for one instead of raising.
      @swatch = @discipline.present? && @discipline.swatch ||
                (@resource_class.swatch if @resource_class.respond_to?(:swatch)) ||
                @project.present? && @project.swatch ||
                Swatch.find_by(name: 'app_theme')
    end

    def setup_form
      instance_variable_set(resource_var_name, @tagable)
      set_swatch
      @schema = @discipline.schema_for_form.with_indifferent_access
      # prefix parts is a hash from parsing the tag prefix against the schema type for the tag's discipline.
      # Used in the prefix build sub form. Nil means prefix is not conforming (may be new tag...)
      @parts = @tag.prefix_parts
      @locations = policy_scope(Location)
      # Hook for model-specific form setup
      setup_additional_form_data
    end

    def failed_to_save
      # If we get here, there was a validation error preventing save
      # @tag and @tagable have been set in the calling action
      return_action = @tagable.persisted? ? :edit : :new
      setup_form
      render template: "#{@resource_class.model_name.collection}/#{return_action}", status: :unprocessable_content
    end


    # Provide the instance variable name expected by resource forms, e.g. @cable
    def resource_var_name
      "@" + @resource_class.model_name.element
    end

    # Provide the instance variable name expected by resource forms, e.g. @cable
    def resources_var_name
      "@" + @resource_class.model_name.element.pluralize
    end

    # Override to specify model-specific form setup
    def setup_additional_form_data
      # Override in model specific controller for model-specific setup
    end

    # Override to specify model-specific post-creation logic
    def after_create_hook(resource)
      # Override in subclass for model-specific logic (e.g., circuits creation)
    end

    # Override to specify model-specific post-update logic
    def after_update_hook(resource)
      # Override in subclass for model-specific logic
    end

    def extend_tagable
      extension = "#{@resource_class.name}Extension".safe_constantize
      extend extension if extension
    end

    def tag_params
      params.require(@resource_class.model_name.param_key)
            .require(:tag)
            .permit(
              :stage,
              :prefix,
              :serial,
              :suffix,
              :service,
              :location_id,
              :parent_id,
              :notes
            )
    end

    # === Importable concern hooks (see app/controllers/concerns/importable.rb) ===

    def importer_key
      # e.g. "electrical/motors" - matches Import::Base's own registry key
      # formula (model_class.name.underscore.pluralize), resolved
      # dynamically since this one controller serves every tagable type.
      @resource_class.name.underscore.pluralize
    end

    def authorize_import!
      authorize @discipline.tags.build(tagable_type: @type), :import?
    end

    # === ExportableResource concern hooks (see app/controllers/concerns/exportable_resource.rb) ===

    def export_model_class
      @resource_class
    end

    def export_records
      discipline_tagables.ransack(tag_search_params).result.includes(tag: { discipline: :project, parent: {} })
    end

    def authorize_export!
      authorize @discipline.tags.build(tagable_type: @type), :export?
    end

    # This controller has no view path of its own - every action renders
    # from @resource_class's own view directory instead (see #index/#show/
    # etc. above) - overridden to match, rather than the default
    # app/views/tagables/import.html.erb Importable's own version assumes.
    def render_import_form(status: nil)
      render(**{ template: "#{@resource_class.model_name.collection}/import", status: status }.compact)
    end
end
