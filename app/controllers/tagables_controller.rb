class TagablesController < ApplicationController
    include Importable
    include Versionable

    before_action :authenticate_user!
    before_action :require_project!, only: [:new, :create, :edit, :update, :import, :create_import]
    before_action :set_tagable, only: [:show, :edit, :update, :destroy, :show_version, :restore_version]
    # import/create_import (see app/controllers/concerns/importable.rb) need
    # @discipline/@type resolved the same way index does - set_discipline/
    # set_type aren't before_actions elsewhere in this controller (index/new/
    # create call them directly instead), so these are dedicated
    # registrations, not extensions of an existing one.
    before_action :set_discipline, :set_type, :set_swatch, only: [:import, :create_import]

    # Main abstracted methods
    # GET /index - abstracted index action with proper authorization
    # This method will set the resources instance variable (e.g., @motors, @switchboards)
    # in accordance with the policy scope for the resource, ransack seach params, and pagy.
    def index
      set_discipline
      set_type
      authorize Tag
      @scope = tagable_scope(@resource_class)
        .joins(:tag)
        .where(tags: { discipline_id: @discipline.id })
      @q = @scope.ransack(params[:q])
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
      if @tag.save
        message = @parent.is_a?(Tag) ?
          t('flash.tagables.assigned_to', resource_name: t("activerecord.models.#{@resource_class.model_name.i18n_key}.one"), id: @tagable.id, tag: @tag.label) :
          t('flash.tagables.created_and_assigned', resource_name: t("activerecord.models.#{@resource_class.model_name.i18n_key}.one"), id: @tagable.id, tag: @tag.label)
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
      @parents = @tag.prospective_parents(policy_scope(Tag)).order(:discipline_id, :full_tag)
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
              :location,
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

    # This controller has no view path of its own - every action renders
    # from @resource_class's own view directory instead (see #index/#show/
    # etc. above) - overridden to match, rather than the default
    # app/views/tagables/import.html.erb Importable's own version assumes.
    def render_import_form(status: nil)
      render(**{ template: "#{@resource_class.model_name.collection}/import", status: status }.compact)
    end
end
