# Mixed into a discipline-nested model's own generated controller (see
# NestedResourcesController) to add the bulk copy-from-another-project
# entry point - mirrors Importable's shape (plain actions, host
# controller's own before_actions/@parent resolve the rest). Single-copy
# (the show page's "Copy" button/copy_from_id) is driven by
# NestedResourcesController#after_build_hook, reachable by any nested
# resource whose own controller doesn't override that hook without
# calling super. CableType's own hand-written controller calls super (see
# its own after_build_hook); ChangeManagement::Order/Proposal's don't, so
# single-copy is a deliberate no-op for them - see those controllers' own
# after_build_hook - this concern only adds the bulk, from-project
# method, still opt-in via --import (bulk half only supported for
# --nesting=discipline - see ScaffoldGenerator).
#
# Unlike TagablesController's own copy support, there's no Tag layer here -
# #copy_resource/#create_copies_resource work directly on resource_class
# rows, scoped by their own discipline_id column.
module CopyableResource
  extend ActiveSupport::Concern

  # GET /disciplines/1/resources/copy
  def copy_resource
    authorize new_resource_probe, :copy?
    # resource_class/index_path are private controller methods, not
    # reachable from the shared copyable_resource views below by bare name -
    # set as ivars here the same way every other NestedResourcesController
    # action already does for its own form/index variables.
    @resource_class = resource_class
    @index_path = helpers.public_send(index_path, @parent)
    @copy_path = helpers.public_send("copy_discipline_#{resource_class.model_name.route_key}_path", @parent)
    if params[:source_discipline_id].present?
      setup_copy_candidates
    else
      setup_copy_picker
    end
    set_swatch
    render template: "copyable_resource/copy"
  end

  # POST /disciplines/1/resources/copy
  def create_copies_resource
    authorize new_resource_probe, :copy?
    source_discipline = Discipline.find_by(id: params[:source_discipline_id])
    raise ApplicationController::ConflictError, :out_of_scope if source_discipline.nil?
    successes, failures = copy_selected_resources(source_discipline)
    human_name = resource_class.model_name.human(count: successes)
    flash[:success] = [t('flash.copyable_resource.copies_created', count: successes, resource_name: human_name)] if successes > 0
    flash[:alert] = t('flash.copyable_resource.copies_failed', count: failures, resource_name: resource_class.model_name.human(count: failures)) if failures > 0
    redirect_to helpers.public_send(index_path, @parent)
  end

  private

    # #copy_resource's project/discipline picker step - every project other
    # than the destination's own, same reasoning as TagablesController's
    # own #setup_copy_picker.
    def setup_copy_picker
      @source_projects = policy_scope(Project).where.not(id: @parent.project_id)
    end

    # #copy_resource's candidate-list step. policy_scope(resource_class)
    # can't reach a foreign project's rows (current_project-scoped - see
    # DisciplineResourcePolicy::Scope), so this queries directly once
    # #copy_from? has authorized browsing the chosen source discipline at
    # all - same coarse, once-per-discipline check as TagablesController's
    # own candidate list.
    def setup_copy_candidates
      @source_discipline = Discipline.find_by(id: params[:source_discipline_id])
      raise ApplicationController::ConflictError, :out_of_scope if @source_discipline.nil?
      authorize resource_class.new(discipline: @source_discipline), :copy_from?
      @candidates = resource_class.where(discipline_id: @source_discipline.id)
    end

    # #create_copies_resource's per-row commit. Re-authorizes each source
    # row individually (not just the discipline once, the way
    # #copy_resource above does for rendering the list) as a defence
    # against a tampered id list.
    def copy_selected_resources(source_discipline)
      successes = 0
      failures = 0
      Array(params[:resource_ids]).each do |source_id|
        source = resource_class.find_by(id: source_id, discipline_id: source_discipline.id)
        next if source.nil?
        authorize source, :copy_from?
        new_resource = @parent.public_send(resource_class.model_name.plural)
          .build(Copyable.attributes_for_copy(source, exclude_fk: "discipline_id"))
        after_bulk_copy_build_hook(new_resource, source)
        new_resource.assign_attributes(Copyable.resolve_catalog_references(source, @parent))
        if new_resource.valid?
          new_resource.save ? successes += 1 : failures += 1
        else
          failures += 1
        end
      end
      [successes, failures]
    end

    # Override for model-specific fixups after a bulk-copy row is built
    # but before catalog-reference resolution/validation - e.g.
    # CableType's own delegated_type detail, which
    # Copyable.attributes_for_copy's blind column copy would otherwise
    # silently repoint at the SOURCE's own persisted detail row, the same
    # bug CableTypesController#after_build_hook's own comment documents
    # for single-copy (confirmed here the same way - empirically, via a
    # failing assumption in a real test, not a hunch). Default: no-op.
    def after_bulk_copy_build_hook(new_resource, source)
    end
end
