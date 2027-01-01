# frozen_string_literal: true
require "test_helper"
require "helpers/test_setup_helpers"
module SystemTestHelpers
  extend ActiveSupport::Concern
  include TestSetupHelpers

  def setup_common_data
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
  end

  private # Helper methods

    def resource_name
      self.class.name.sub('SystemTest', '').singularize
    end

    def resource_class
      resource_name.safe_constantize
    end

    def field_type(field)
      if resource_class.defined_enums.key?(field.to_s)
        # Checks both the model-specific pluralized key and the shared one
        # (see ApplicationRecord#enum_translation_key) - a field whose enum
        # is shared has no model-specific translation at all, only the
        # singular key under activerecord.attributes.enums.
        if I18n.exists?("activerecord.attributes.#{resource_class.model_name.i18n_key}.#{field.to_s.pluralize}") ||
           I18n.exists?("activerecord.attributes.enums.#{field}")
          :translated_enum
        else
          :enum
        end
      elsif association = resource_class.reflect_on_association(field)
        if association.polymorphic?
          :polymorphic
        else
          :reference
        end
      else
        resource_class.type_for_attribute(field)&.type
      end
    end

    def association_for_field(klass, field_name)
      klass.reflect_on_all_associations(:belongs_to)
           .find { |a| a.foreign_key.to_s == field_name.to_s }
    end

    # Electrical::Heater -> Electrical
    # Document -> nil
    def module_name
        resource_class.name.split('::').count > 1 ? resource_class.name.split('::').first : nil
    end

    # Swatch -> swatches_path
    def index_path
      send("#{resource_class.model_name.route_key}_path")
    end

    # Document -> project_documents_path
    def project_resource_index_path(project)
      send("project_#{resource_class.model_name.route_key}_path", project)
    end

    # Document -> discipline_documents_path(discipline)
    # Electrical::Heater -> discipline_electrical_heaters_path(discipline)
    def discipline_resource_index_path(discipline)
      send("discipline_#{resource_class.model_name.route_key}_path", discipline)
    end

    # Electrical::Heater -> discipline_tagables_path(discipline, tagable_type: "Electrical::Heater")
    def discipline_tagable_resources_path(discipline)
      discipline_tagables_path(discipline, tagable_type: resource_class.name)
    end

    # Document -> document_path
    # Electrical::Heater -> electrical_heater_path
    def resource_path(resource)
      send("#{resource_class.model_name.singular_route_key}_path", resource)
    end

    # Swatch -> new_swatch_path
    def new_resource_path
      send("new_#{resource_class.model_name.singular_route_key}_path")
    end

    # Document -> new_document_path(discipline)
    # Electrical::Heater -> new_discipline_electrical_heater_path(discipline)
    def new_discipline_resource_path(discipline)
      send("new_discipline_#{resource_class.model_name.singular_route_key}_path", discipline)
    end

    # Electrical::Heater -> new_tag_electrical_heater_path
    def new_tag_resource_path(tag)
      send("new_tag_#{resource_class.model_name.singular_route_key}_path", tag)
    end

    # Document -> edit_document_path
    # Electrical::Heater -> edit_electrical_heater_path
    def edit_resource_path(resource)
      send("edit_#{resource_class.model_name.singular_route_key}_path", resource)
    end

    # Document -> documents
    # Electrical::Heater -> electrical.heaters
    # Electrical::Heater -> electrical.heaters
    def view_key
      resource_class.model_name.name.gsub("::", ".").underscore.pluralize
    end

    def assert_sort_link(field, label)
      link = find("table thead a", text: label, exact_text: true)
      uri = URI.parse(link[:href])
      params = Rack::Utils.parse_nested_query(uri.query)
      assert_equal field.to_s, params.dig("q", "s")&.split.first
    end
    
    # Assertions
    def index_assertions
      assert_text @index_header
      assert page.title.include?(@index_title)
      index_field_assertions
    end
    
    # This assertion is generalised for project resource indexes, 
    # the including module shall provide the expected header and title as instance variables
    def project_resource_index_assertions
      assert_text @project_resource_index_header
      assert page.title.include?(@project_resource_index_title)

      assert_nav_button(:show_project, @project) # Link back to project resource view
      assert_nav_button(:show, @resource, icon_only: true) # Link to resource show view

      index_field_assertions
    end

    def index_field_assertions
      # Ransack search fields
      @search_fields.each do |field|
        case field_type(field)
        when :integer
          assert_selector "input[name='q[#{field}_eq]']"
        when :translated_enum, :enum
          resource_class.enum_search_options(field).each do |label, value|
            assert_selector "select[name='q[#{field}_eq]'] option[value='#{value}']", text: label
          end
        else
          assert_selector "input[name='q[#{field}_cont]']"
        end
      end

      # Ransack sort headers
      @index_fields.each do |field|
        assert_selector "a[href*='q%5Bs%5D=#{field}']" unless field_type(field).in?([:text, :jsonb, :polymorphic])
      end
      
      # Data
      field_display_assertions(@index_fields)
    end

    # check_project_index: false for a model whose project-wide index can
    # be gated separately from its discipline-scoped one (see
    # CableTypePolicy#index?) - a discipline-scoped-only accredited user
    # never sees that button, so the including test overrides this case.
    def show_assertions(check_project_index: true)
      assert_text I18n.t("#{view_key}.show.header", label: @resource.long_label)
      assert page.title.include?(I18n.t("#{view_key}.show.title"))

      # Navigation
      if check_project_index
        assert_nav_button(:index_project, path: project_resource_index_path(@project), label: @project.code) # Link back to project resource index
      end
      # Resources with no discipline at all (project-only nesting, e.g.
      # Location) have no discipline index button to check.
      if @discipline.present?
        assert_nav_button(:index_discipline, path: discipline_resource_index_path(@discipline), label: @discipline.code) # Link back to discipline resource index
      end

      # Field labels - human_attribute_name, not a raw I18n.t lookup, so
      # a field using the shared cross-model attributes.<field> fallback
      # (see IngressProtected) resolves the same way the page itself does.
      @show_fields.each do |field|
        assert_text resource_class.human_attribute_name(field)
      end

      # Field data 
      field_display_assertions(@show_fields)

      # Associations
      @show_associations.each do |association|
        if @resource.send(association).present?
          collapsible_assertions(@resource, association)
        else
          # Text for unassigned association varies depending on association type.
          # If it is important, test it in the calling class.
        end
      end
    end

    def assert_nav_button(action, record = nil, path: nil, label: nil, icon_only: false)
      label ||= I18n.t("actions.#{action}")

      case action
      when :delete
        path ||= polymorphic_path(record)
        assert_selector "form[action='#{path}']"
        # text: "" is a substring match - it's satisfied by any text at all,
        # not just an empty one, so it can never actually catch an icon-only
        # button that unexpectedly gained a visible label. exact_text does.
        if icon_only
          assert_selector "form[action='#{path}'] button", exact_text: ""
        else
          assert_selector "form[action='#{path}'] button", text: label
        end

        # Rails method override
        assert_selector "form[action='#{path}'] input[name='_method'][value='delete']",
                        visible: false
      else
        path ||= polymorphic_path(record)
        if icon_only
          assert_selector "a[href='#{path}']", exact_text: ""
        else
          assert_link label, href: path
        end
      end
    end

    def assert_tagable_nav_button(action, record = nil, path: nil, tagable_type: nil, label: nil, icon_only: false)
      label ||= I18n.t("actions.#{action}")

      case action
      when :delete
        path ||= tag_tagable_path(record.tag)
        assert_selector "form[action='#{path}'] button", text: icon_only ? "" : label

        # Rails method override
        assert_selector "form[action='#{path}'] input[name='_method'][value='delete']",
                        visible: false
        return
      when :new
        if record.is_a?(Tag)
          path ||= new_tag_tagable_path(record.tag)
        elsif record.is_a?(Discipline)
          path ||= new_discipline_tagable_path(record, tagable_type: tagable_type || resource_name)
        else
          raise ArgumentError, "assert_tagable_nav_button(:new, ...) expects a Tag or Discipline, got #{record.class}"
        end
        label = [I18n.t("actions.#{action}"), resource_class.model_name.human].join(' ')
      when :copy_tagable
        if record.is_a?(Tag)
          path ||= new_discipline_tagable_path(record.discipline, tagable_type: tagable_type || resource_name, copy_from_tag_id: record.id)
        else
          raise ArgumentError, "assert_tagable_nav_button(:copy_tagable, ...) expects a Tag, got #{record.class}"
        end
        label = [I18n.t("actions.copy"), resource_class.model_name.human].join(' ')
      when :edit
        path ||= edit_tag_tagable_path(record.tag)
      else
        path ||= tag_tagable_path(record.tag)
      end
      if icon_only
        assert_link "", href: path
      else
        assert_link label, href: path
      end
    end

    def assert_nav_button_disabled(action, label: nil)
      label ||= I18n.t("actions.#{action}")

      assert_selector "button.disabled", text: label
      assert_no_selector "a", text: label
    end

    def refute_delete(path)
      assert_no_selector "form[action='#{path}'] input[name='_method'][value='delete']"
    end

    # Helpers for any vanilla-jsoneditor instance mounted by
    # app/javascript/controllers/json_editor_controller.js - i.e. any
    # ViewHelper#form_field/#show_attribute field using type: :jsonb. `scope`
    # is a CSS selector for the element carrying data-controller="json-editor"
    # (or any unique ancestor of it), needed to disambiguate when a page
    # mounts more than one editor.

    def json_editor_container(scope)
      find("#{scope} [data-json-editor-target='container']", visible: :all)
    end

    def assert_json_editor_text(scope, text)
      within(json_editor_container(scope)) { assert_text text }
    end

    def json_editor_read_only?(scope)
      page.evaluate_script(<<~JS)
        !!document.querySelector("#{scope} [data-json-editor-target='container'] .jse-readonly")
      JS
    end

    def assert_json_editor_read_only(scope)
      assert json_editor_read_only?(scope), "expected the JSON editor at #{scope} to be read-only"
    end

    def assert_json_editor_editable(scope)
      refute json_editor_read_only?(scope), "expected the JSON editor at #{scope} to be editable"
    end

    def assert_no_json_editor_menu_bar(scope)
      has_menu_bar = page.evaluate_script(<<~JS)
        !!document.querySelector("#{scope} [data-json-editor-target='container'] .jse-menu")
      JS
      assert_not has_menu_bar, "expected no menu bar (mode switcher) on the JSON editor at #{scope}"
    end

    # Container height is 0 while hidden (e.g. behind a collapsed section or
    # an unselected mode) - useful for confirming an editor that mounted
    # while hidden became correctly sized once revealed (see
    # json_editor_controller.js#refresh).
    def json_editor_container_height(scope)
      page.evaluate_script(<<~JS).to_f
        document.querySelector("#{scope} [data-json-editor-target='container']")?.getBoundingClientRect().height || 0
      JS
    end

    def assert_json_editor_visible(scope)
      assert json_editor_container_height(scope) > 0, "expected the JSON editor at #{scope} to be visible with non-zero height"
    end

    def assert_json_editor_hidden(scope)
      assert_equal 0, json_editor_container_height(scope), "expected the JSON editor at #{scope} to be hidden (zero height)"
    end

    def collapsible_assertions(object, association, header: :none)
      assert object.respond_to?(association), "Object #{object.class} does not respond to #{association}"
      record = object.public_send(association)
      case header
      when :model
        id_text = record.model_name.element
        header_text = t("activerecord.models.#{record.model_name.i18n_key}.one",
                        default: record.class.model_name.human)
      when :association
        id_text = association.to_s
        header_text = I18n.t("activerecord.attributes.#{object.model_name.i18n_key}.#{association}", 
            default: association.to_s.humanize)
      else
        if object.class.reflect_on_association(association).polymorphic?
          id_text = record.model_name.element
          header_text = I18n.t("activerecord.models.#{record.model_name.i18n_key}.one",
                          default: record.model_name.human)
        else
          id_text = association.to_s
          header_text = I18n.t("activerecord.attributes.#{object.model_name.i18n_key}.#{association}", 
              default: association.to_s.humanize)
        end
      end
      component_id = "#{id_text}_#{record.id}_details"
      header_id = "#{component_id}_header"
      assert_text header_text
      # Should start collapsed
      refute_selector "##{component_id}", visible: true
      assert_selector "##{component_id}", visible: :all
      find("##{header_id}").click
      assert_selector "##{component_id}.show", visible: :all
      assert_selector "##{header_id}[aria-expanded='true']"
      # Card shall include a link to the associated resource - except
      # CableType's own delegated detail classes, which have no route of
      # their own and only ever appear on their owning cable_type's own
      # show page, so a "jump to" link there would always point back at
      # the page already being viewed.
      unless record.is_a?(CableTypeDetailable)
        # Tagables have no route of their own either - the card's nav_link
        # reaches them via their tag - so mirror that here instead of
        # polymorphic_path(record).
        href = if record.class.respond_to?(:name) && Tag.safe_tagable_types.include?(record.class.name)
          tag_tagable_path(record.tag)
        else
          polymorphic_path(record)
        end
        assert_link href: href
      end
    end

    # Sibling to collapsible_assertions, for a collapsible that wraps a
    # plain attribute value (e.g. Discipline#prefix_schema) rather than an
    # association - there's no associated record to derive a DOM id, model
    # name, or link target from, so the id and header text are passed
    # directly instead of computed.
    def collapsible_attribute_assertions(dom_id:, header_text:)
      header_id = "#{dom_id}_header"
      assert_text header_text
      # Should start collapsed
      refute_selector "##{dom_id}", visible: true
      assert_selector "##{dom_id}", visible: :all
      find("##{header_id}").click
      assert_selector "##{dom_id}.show", visible: :all
      assert_selector "##{header_id}[aria-expanded='true']"
      # A second click closes it again.
      find("##{header_id}").click
      refute_selector "##{dom_id}.show", visible: :all
      assert_selector "##{header_id}[aria-expanded='false']"
    end

    def children_collapsible_assertions(parent, association)
      record = parent.public_send(association)
      component_id = "#{parent.model_name.element}_#{association}_links"
      header_id = "#{component_id}_header"
      # Should start collapsed
      refute_selector "##{component_id}", visible: true
      assert_selector "##{component_id}", visible: :all
      find("##{header_id}").click
      assert_selector "##{component_id}.show", visible: :all
      # Card shall include a link to each child resource
      record.each do |child|
        assert_link href: polymorphic_path(child)
      end
    end

    def tag_card_assertions
      collapsible_assertions(@resource, :tag)
    end

    def tag_detail_assertions(tag)
      assert_text I18n.t("activerecord.attributes.tag.full_tag")
      assert_text I18n.t("activerecord.attributes.tag.service")
      assert_text I18n.t("activerecord.attributes.tag.stage")
      assert_text I18n.t("activerecord.attributes.tag.location")
      assert_text I18n.t("activerecord.attributes.tag.notes")
      assert_text I18n.t("activerecord.attributes.tag.tagable_type")

      assert_text tag.label
      assert_text tag.service
      assert_text tag.stage
      assert_text tag.location.label if tag.location
      assert_text tag.notes
      assert_text tag.tagable_type.safe_constantize.model_name.human
    end

    def new_resource_form_assertions
      # Field labels
      form_labels_assertions(@new_fields)
      # Data fields - test existence only for new forms
      field_form_new_assertions(@new_fields)
      # Form buttons
      assert_selector "button[type='submit']"
      assert_selector "a.btn.btn-warning", text: I18n.t('actions.discard')
    end

    def edit_resource_form_assertions
      # Field labels
      form_labels_assertions(@edit_fields)
      # Data fields - test values for edit forms
      field_form_edit_assertions(@edit_fields)
      # Form buttons
      assert_selector "button[type='submit']"
      assert_selector "a.btn.btn-warning", text: I18n.t('actions.discard')
    end

    def form_labels_assertions(fields)
      # Field labels
      fields.each do |field, value|
        case field_type(field)
        when :reference
          if I18n.exists?("activerecord.attributes.#{resource_class.model_name.i18n_key}.#{field}_id")
            label = I18n.t("activerecord.attributes.#{resource_class.model_name.i18n_key}.#{field}_id")
          else
            associated = resource_class.reflect_on_association(field).klass
            label = I18n.t("activerecord.models.#{associated.model_name.i18n_key}.one")
          end
          assert_text label
        when :polymorphic
          assert_text I18n.t("activerecord.attributes.#{resource_class.model_name.i18n_key}.#{field}_id")
          assert_text I18n.t("activerecord.attributes.#{resource_class.model_name.i18n_key}.#{field}_type")
        else
          # human_attribute_name, not a raw I18n.t lookup, so a field
          # using the shared cross-model attributes.<field> fallback
          # (see IngressProtected) resolves the same way the page itself does.
          assert_text resource_class.human_attribute_name(field)
        end
      end
    end

    # Tag fields for nested form
    def tag_form_assertions(tag = nil)
      # Field labels
      assert_text I18n.t('activerecord.attributes.tag.stage')
      assert_text I18n.t('activerecord.attributes.tag.prefix')
      assert_text I18n.t('activerecord.attributes.tag.serial')
      assert_text I18n.t('activerecord.attributes.tag.suffix')
      assert_text I18n.t('activerecord.attributes.tag.service')
      assert_text I18n.t('activerecord.attributes.tag.location')
      assert_text I18n.t('activerecord.attributes.tag.notes')
      assert_text I18n.t('activerecord.attributes.tag.tagable_type')

      # Data fields
      assert_field "#{resource_class.model_name.param_key}[tag][stage]", with: tag.present? ? tag.stage : ""
      assert_field "#{resource_class.model_name.param_key}[tag][serial]", with: tag.present? ? tag.serial.to_s.rjust(tag.discipline.project.tag_serial_digits, '0') : "0000"
      assert_field "#{resource_class.model_name.param_key}[tag][suffix]", with: tag.present? ? tag.suffix : ""
      assert_field "#{resource_class.model_name.param_key}[tag][service]", with: tag.present? ? tag.service : ""
      assert_selector "select[name='#{resource_class.model_name.param_key}[tag][location_id]']"
      if tag.present? && tag.location.present?
        assert_selector "select[name='#{resource_class.model_name.param_key}[tag][location_id]'] " \
          "option[value='#{tag.location_id}'][selected]"
      end
      assert_field "#{resource_class.model_name.param_key}[tag][notes]", with: tag.present? ? tag.notes : ""
      assert_text resource_class.model_name.human
      
      # Prefix elements depend on discipline prefix schema.
      case @discipline.schema_for_form[:type]
      when 'default'
        assert_field "#{resource_class.model_name.param_key}[tag][prefix]"
      when 'dim1'
        assert_selector "select[name='#{resource_class.model_name.param_key}[tag][prefix]']"
      when 'dim2'
        assert_selector "select[name='part1']"
        assert_selector "select[name='part2']"
        assert_selector "[data-tag-prefix-target='prefix'][readonly]"
      when 'isa51'
        assert_selector "select[name='measured_variable']"
        assert_selector "select[name='modifier']"
        assert_selector "select[name='function']"
        assert_selector "select[name='modifier_function']"
        assert_selector "[data-tag-prefix-target='prefix'][readonly]"
      end
    end

    # Form operations
    # Tag fields
    def fill_in_tag_fields
      fill_in "#{resource_class.model_name.param_key}[tag][stage]", with: @tag.stage
      fill_in_prefix_field
      @saved_serial = @tag.next_serial
      fill_in "#{resource_class.model_name.param_key}[tag][serial]", with: @saved_serial
      fill_in "#{resource_class.model_name.param_key}[tag][suffix]", with: @tag.suffix
      fill_in "#{resource_class.model_name.param_key}[tag][service]", with: @tag.service
      if @tag.location.present?
        find("select[name='#{resource_class.model_name.param_key}[tag][location_id]'] option[value='#{@tag.location_id}']").select_option
      end
      fill_in "#{resource_class.model_name.param_key}[tag][notes]", with: @tag.notes
    end

    def fill_in_prefix_field
      # Tagable models should set prefix in accordance with their discipline prefix schema.
      # Fall back to selecting the first key from each selector field
      case @discipline.schema_for_form[:type]
      when 'default'
        fill_in "#{resource_class.model_name.param_key}[tag][prefix]", with: @tag.prefix
        @saved_prefix = @tag.prefix
      when 'dim1'
        @saved_prefix = @discipline.schema_for_form.with_indifferent_access[:prefix].keys.last
        find("select[name='#{resource_class.model_name.param_key}[tag][prefix]'] option[value='#{@saved_prefix}']").select_option
      when 'dim2'
        value1 = @discipline.schema_for_form.with_indifferent_access[:part1].keys.last
        value2 = @discipline.schema_for_form.with_indifferent_access[:part2].keys.last
        @saved_prefix = value1 + value2
        find("select[name='part1'] option[value='#{value1}']").select_option
        find("select[name='part2'] option[value='#{value2}']").select_option
      when 'isa51'
        mv = @discipline.schema_for_form.with_indifferent_access[:measured_variable].keys.last
        of = @discipline.schema_for_form.with_indifferent_access[:output_function].keys.last
        @saved_prefix = mv + of
        find("select[name='measured_variable'] option[value='#{mv}']").select_option
        find("select[name='function'] option[value='#{of}']").select_option
      end
    end

    def fill_in_resource_fields
      # Set all attributes to the values provided, default to @resource if nil
      @new_fields.each do |field, value|
        key = "#{resource_class.model_name.param_key}"
        name = "#{key}[#{field}]"
        value = value.nil? ? @resource.send(field) : value
        case field_type(field)
        when :translated_enum
          # field, not field.to_s.pluralize - see field_form_edit_assertions.
          select(resource_class.human_enum_name(field, value), from: name)
        when :enum
          find("select[name='#{name}'] option[value='#{value}']").select_option
        when :reference
          if value.is_a?(ActiveRecord::Base)
            find("select[name='#{key}[#{field}_id]'] option[value='#{value.id}']").select_option
          end
        when :polymorphic
          if value.is_a?(ActiveRecord::Base)
            find("select[name='#{key}[#{field}_type]'] option[value='#{value.class.name}']").select_option
            find("select[name='#{key}[#{field}_id]'] option[value='#{value.id}']").select_option
          end
        when :integer, :float, :decimal
          fill_in name, with: value.to_s
        when :boolean
          check name if value
        when :date, :datetime # [TODO] test datetime-local
          fill_in name, with: value.to_s
        when :text
          fill_in name, with: value.to_s
        when :jsonb
        else # string, etc.
          fill_in name, with: value.to_s
        end
      end
      fill_in_model_specific_fields
    end

    # The value a view shows for a field. Override in a test class where a
    # view shows something other than the raw attribute.
    def displayed_value(field)
      @resource.send(field)
    end

    def field_display_assertions(fields)
      # For show views - tests displayed text values
      fields.each do |field|
        value = displayed_value(field)
        case field_type(field)
        when :translated_enum
          assert_text resource_class.human_enum_name(field, value)
        when :enum
          assert_text value.to_s
        when :reference, :polymorphic
          # No assertions, as references have variable display. Test in including module.
        when :float, :decimal
          # No assertions, format varies. Test in including module.
        when :boolean
          # [TODO decide on a standard clear presentation for booleans and test it.]
          # assert_selector "input[type='checkbox'][checked='#{value}']", visible: false
        when :date, :datetime
          assert_text I18n.l(value, format: :default)
        when :text
          assert_text value.to_s.first(10)
        when :jsonb
          # Rendered by the JSON editor in the browser; see assert_json_editor_text.
        else # string, text, integer, etc.
          assert_text value.to_s
        end
      end
    end

    def field_form_edit_assertions(fields)
      # For edit forms - tests form field values with existing resource data
      fields.each do |field, value|
        key = "#{resource_class.model_name.param_key}"
        name = "#{key}[#{field}]"
        value = @resource.send(field) # Value will initially be original value from @resource
        case field_type(field)
        when :translated_enum
          # field, not field.to_s.pluralize - human_enum_name pluralizes
          # internally (matches field_display_assertions's own usage
          # above). Passing it already-pluralized happened to work by
          # coincidence while every translated enum was model-specific
          # (pluralize of a plural is a no-op, and that's the shape the
          # model-specific key always used) - it breaks against a shared
          # enum's singular key (see ApplicationRecord#enum_translation_key).
          assert_selector "select[name='#{name}'] option[selected]",
              text: resource_class.human_enum_name(field, value)
        when :enum
          assert_selector "select[name='#{name}'] option[selected]", text: value
        when :reference
          assert_selector "select[name='#{key}[#{field}_id]']"
        when :polymorphic
          assert_selector "select[name='#{key}[#{field}_type]']"
          assert_selector "select[name='#{key}[#{field}_id]']"
        when :integer, :float, :decimal
          assert_field name, with: value.to_s, type: 'number'
        when :boolean
          assert_field name, checked: value ? true : false
        when :date, :datetime # [TODO] test datetime-local
          expected = value&.strftime("%Y-%m-%dT%H:%M")
          assert_field name, with: expected
        when :jsonb
          assert_selector "[data-controller='json-editor'] [data-json-editor-target='container']"
          assert_selector "input[type='hidden'][name='#{name}']", visible: :all
        when :text
          assert_field name, with: value.to_s, type: 'textarea'
        else # string, text, integer, etc.
          assert_field name, with: value.to_s, type: 'text'
        end
      end
    end

    def field_form_new_assertions(fields)
      # For new forms - tests that form fields exist (no values expected)
      fields.each do |field, value|
        key = "#{resource_class.model_name.param_key}"
        name = "#{key}[#{field}]"
        case field_type(field)
        when :translated_enum, :enum
          assert_selector "select[name='#{name}']"
        when :reference
          assert_selector "select[name='#{key}[#{field}_id]']"
        when :polymorphic
          assert_selector "select[name='#{key}[#{field}_type]']"
          assert_selector "select[name='#{key}[#{field}_id]']"
        when :integer, :float, :decimal
          assert_field name, type: 'number'
        when :boolean
          assert_selector "input[type='checkbox'][name='#{name}']"
        when :date, :datetime # [TODO] test datetime-local
          assert_field name, type: 'datetime-local'
        when :jsonb
          assert_selector "[data-controller='json-editor'] [data-json-editor-target='container']"
          assert_selector "input[type='hidden'][name='#{name}']", visible: :all
        when :text
          assert_field name, type: 'textarea'
        else # string, text, integer, etc.
          assert_field name, type: 'text'
        end
      end
    end

    def click_delete(path)
      within "form[action='#{path}']" do
        accept_confirm do
          find("button[type='submit']").click
        end
      end
    end

    # Selects an option from a Tom Select-enhanced field (see
    # app/javascript/controllers/tom_select_controller.js) by typing into it
    # and clicking the matching remote-loaded result. field_id is the
    # underlying <select>'s id (e.g. "tag_parent_id", not the Tom Select
    # wrapper) - Capybara's own `select`/`find(..., from:)` can't be used
    # here, since Tom Select hides the original <select> and only the
    # currently-selected option (if any) is ever rendered server-side.
    def select_via_tom_select(field_id, with:)
      find("##{field_id}-ts-control").click
      find("##{field_id}-ts-control").set(with)
      find("##{field_id}-ts-dropdown .option", text: with).click
      # Tom Select keeps keyboard focus on its own control after a selection
      # (correct behavior for a real keyboard user) - but with that focus
      # still in place, a native Selenium click on another element (e.g. a
      # submit button) right afterwards silently does nothing in this
      # Chrome/chromedriver combination: no error, no request, no page
      # change. Confirmed by comparing a real click (no-op) against a JS
      # requestSubmit() (works) on an otherwise-identical form. Tabbing
      # away first, as a real keyboard user naturally would when done with
      # the field, avoids it.
      find("##{field_id}-ts-control").native.send_keys(:tab)
    end

end