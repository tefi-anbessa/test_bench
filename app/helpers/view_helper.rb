module ViewHelper
  def show_attribute(record, attr, type: :string, label_cols: 4, value_cols: 8, **options)
    label = record.class.human_attribute_name(attr)
    # A polymorphic association's stored *_type can be stale data pointing
    # at a class that no longer exists under that name (e.g. a module
    # rename that never backfilled old rows) - #send raises NameError
    # while resolving it, before the :association case below even gets a
    # chance to check presence. Treat that the same as any other invalid/
    # missing association, not as an unhandled error.
    # options[:value] shows a value other than the attribute's own, under
    # the attribute's label (e.g. a tag's label under "Tag").
    value = begin
      options.key?(:value) ? options.delete(:value) : record.send(attr)
    rescue NameError => e
      Rails.logger.warn "show_attribute: #{record.class}##{attr} could not be resolved - #{e.message}"
      :invalid
    end
    case type
    when :association
      if value == :invalid
        value_section = I18n.t("show.invalid", model: label)
      elsif value.present?
        value_section = index_link(action: :show, record: value)
      else
        value_section = I18n.t("index.unassigned")
      end
      content_tag(:div, class: "row mb-1") do
        content_tag(:span, label + ": ", class: "col-#{label_cols} text-muted") +
        content_tag(:span, value_section, class: "col-#{value_cols}")
      end
    when :string, :enum, :integer
      value ||= options.delete(:default)
      content_tag(:div, class: "row mb-1") do
        content_tag(:div, label + ": ", class: "col-#{label_cols} text-muted") +
        content_tag(:div, value, class: "col-#{value_cols}")
      end
    when :text
      value ||= options.delete(:default)
      content_tag(:div, class: "mb-1") do
        content_tag(:div, label + ": ", class: "text-muted mb-1") +
        content_tag(:div, class: "p-2 border rounded bg-light-subtle") do
          simple_format(value)
        end
      end
    when :enum_translated
      value = record.class.human_enum_name(attr, value)
      content_tag(:div, class: "row mb-1") do
        content_tag(:div, label + ": ", class: "col-#{label_cols} text-muted") +
        content_tag(:div, value, class: "col-#{value_cols}")
      end
    when :ip
      description = record.ip_rating_description
      value = description.present? ? "#{record.ip_rating} - #{description}" : record.ip_rating
      content_tag(:div, class: "row mb-1") do
        content_tag(:div, label + ": ", class: "col-#{label_cols} text-muted") +
        content_tag(:div, value, class: "col-#{value_cols}")
      end
    when :decimal
      # Accepts the following options:
      # :scale - if present it sets the decimal places to match the db, defaults to 2 if not provided.
      # :precision is ignored for display purposes
      # :units - string
      # :si - if true will display units with SI prefix and scale the number
      scale = options.delete(:scale) || 2
      units = options.delete(:units)
      si = options.delete(:si)
      if units.present? 
        if si
          value_part = format_number(value.to_d, precision: scale, significant: false, units: units)
        else
          value_part = [value.to_d, units].join(' ')
        end
      else
        value_part = number_to_human(value.to_d, precision: scale, significant: false)
      end
        content_tag(:div, class: "row mb-1") do
          content_tag(:div, label + ": ", class: "col-#{label_cols} text-muted") +
          content_tag(:div, value_part, class: "col-#{value_cols}")
      end
    when :float
      # Accepts the following options:
      # :precision is significant digits, defaults to 4
      # :units, string
      # :si - if true will display units with SI prefix and scale the number
      precision = options.delete(:precision) || 4
      units = options.delete(:units)
      si = options.delete(:si)
      if units.present? 
        if si
          value_part = format_number(value.to_f, precision: precision, significant: true, units: units)
        else
          value_part = [value.to_f, units].join(' ')
        end
      else
        value_part = number_to_human(value.to_f, precision: precision, significant: true)
      end
        content_tag(:div, class: "row mb-1") do
          content_tag(:div, label + ": ", class: "col-#{label_cols} text-muted") +
          content_tag(:div, value_part, class: "col-#{value_cols}")
      end
    when :boolean
      # Accepts options for true_label and false_label
      true_label = options.delete(:true_label) || I18n.t("show.true")
      false_label = options.delete(:false_label) || I18n.t("show.false")
      content_tag(:div, class: "row mb-1") do
        safe_join([
          content_tag(:div, "#{label}:", class: "col-#{label_cols} text-muted"),
          content_tag(:div, class: "col-#{value_cols}") do
            if value
              content_tag(:span, class: "text-success", title: true_label, aria: { label: true_label }) do
                safe_join([
                  bs_icon("check-square-fill", width: '1.5rem', height: '1.5rem'),
                  content_tag(:span, true_label, class: "visually-hidden")
                ])
              end
            else
              content_tag(:span, class: "text-muted", title: false_label, aria: { label: false_label }) do
                safe_join([
                  bs_icon("x-square"),
                  content_tag(:span, false_label, class: "visually-hidden")
                ])
              end
            end
          end
        ])
      end
    when :datetime
      content_tag(:div, class: "row mb-1") do
        content_tag(:div, label + ": ", class: "col-#{label_cols} text-muted") +
        content_tag(:div, I18n.l(value, format: :default), class: "col-#{value_cols}")
      end
    when :date
      content_tag(:div, class: "row mb-1") do
        content_tag(:div, label + ": ", class: "col-#{label_cols} text-muted") +
        content_tag(:div, I18n.l(value.to_date, format: :default), class: "col-#{value_cols}")
      end
    when :class
      content_tag(:div, class: "row mb-1") do
        content_tag(:div, label + ": ", class: "col-#{label_cols} text-muted") +
        content_tag(:div, value.safe_constantize.model_name.human, class: "col-#{value_cols}")
      end
    when :jsonb
      # Read-only vanilla-jsoneditor tree view (see
      # app/javascript/controllers/json_editor_controller.js) - no hidden
      # field, since a show view has nothing to submit.
      json_text = value.present? ? value.to_json : "{}"
      content_tag(:div, class: "mb-1") do
        content_tag(:div, label + ": ", class: "text-muted mb-1") +
        content_tag(:div,
            data: {
              controller: "json-editor",
              json_editor_content_value: json_text,
              json_editor_read_only_value: true
            }) do
          content_tag(:div, "", class: "border rounded", style: "min-height: 200px;",
            data: { json_editor_target: "container" })
        end
      end
    end
  end

  def show_association(object, association, header: nil)
    # Abstracted display of dropdown collapsible card for associated records on show view.
    # Expecting object and association variables, accepts header selection, see below. 
    #
    # This method resolves the provided association. 
    # If the association results in a record, it looks for a partial named _card in the record's class' views. 
    # If a partial is found it is rendered.
      # To cater for different types of associations, the card header text is derived as follows:
      # If the caller provides variable header as either :model or :association, the symbol determines the header label.
      #   :model looks for a translation of the record's class name, defaults to class.model_name.human.
      #   :association looks for a translation of the passed association as an attribute of the passed object, defaults to no translation.
      # If header is not present:
      #   For polymorphic associations, the call to render the card passes the translated model name rather than the provided association,
      #   as most polymorphic association names are internal constructs (e.g. tagable, demandable) not meant for UI.
      #   For other associations, if the association's own name matches its target class (e.g. :discipline -> Discipline), the
      #   already-translated model name is reused rather than requiring a second, redundant attributes.<model>.<association> key that
      #   would just repeat it (one source of truth). Only when the name names a distinct role rather than just the target model
      #   (e.g. :parent, self-referential; :feeder on a Circuit) does it fall back to a translation of the association name as an
      #   attribute of the passed object - that's the case a dedicated translation is actually required for.
      # Note that the header text is forwarded as the context variable to the card partial. 
      # The method also forwards id text, following the same path as the header text but sending the association or element name,
      # without translation. The id text is used by cards to place an id on the block for the collapsible controller.
      # Tests need to be aware of which mode is being used.
    # If no partial is found, a link to the associated record is displayed.
    # If the assocation is valid but no associated record is found, unassigned message is displayed, 
    # with label as translation of the association name.
    # If the association is not valid, an invalid message is displayed, with the provided association name.
    header ||= :none
    if object.respond_to?(association)
      record = object.send(association)
      if record.present?
        partial = "#{record.model_name.collection}/card"
        if lookup_context.exists?(partial, [], true)
          # Show a collapsible card for the associated object. 
          case header
          when :model
            # Try to translate the model name of the associated record, default to rails human method. 
            associated = t("activerecord.models.#{record.model_name.i18n_key}.one",
                default: record.class.model_name.human)
            id_text = record.model_name.element
          when :association
            # Set label text to attribute translation, if it exists, otherwise use association without translation. 
            associated = t("activerecord.attributes.#{object.model_name.i18n_key}.#{association}", 
                default: association.to_s.humanize)
            id_text = association
          else
            reflection = object.class.reflect_on_association(association)
            if reflection.polymorphic?
              # Default to the model name of the associated record.
              associated = t("activerecord.models.#{record.model_name.i18n_key}.one",
                  default: record.class.model_name.human)
              id_text = record.model_name.element
            elsif association_name_matches_model?(reflection)
              # The association is just "the standard relationship to this model" - its own
              # name already matches the target class (e.g. :discipline -> Discipline), so the
              # model name translation (already present for every model) is reused instead of a
              # second, redundant attributes.<model>.<association> key.
              associated = t("activerecord.models.#{record.model_name.i18n_key}.one",
                  default: record.class.model_name.human)
              id_text = record.model_name.element
            else
              # The association name names a distinct role, not just the target model (e.g.
              # :parent, self-referential; :feeder on a Circuit) - the model name alone wouldn't
              # distinguish it, so a dedicated translation is required.
              associated = t("activerecord.attributes.#{object.model_name.i18n_key}.#{association}",
                  default: association.to_s.humanize)
              id_text = association
            end
          end
          render partial, object: record, context: associated, id: id_text
        else
          config = NavigationHelper::ACTION_CONFIG[:show] || {}
          # No card available for this type, show a link to the object.
          label = object.class.human_attribute_name(association)
          text = record.label
          path = begin
            polymorphic_path([record])
          rescue NoMethodError, ActionController::UrlGenerationError
            '#'
          end
          disabled = path.nil?
          classes = [
            "col-8",
            "btn",
            "btn-sm",
            "btn-outline-#{config[:bs_color]}",
            ("disabled" if disabled)
          ].compact.join(" ")
          content_tag(:div, class: "row mb-2") do
            content_tag(:div, label, class: "col-4 col-form-label text-muted")
            link_to path,
              class: classes,
              aria: { label: text },
              title: text do
                button_face(config[:bs_icon], text)
              end
          end
        end
      else
        # No record present, show unassigned - same model-name-first
        # preference as the card header above, since there's no loaded
        # record to read a translated model name from directly, but a
        # non-polymorphic association still has a static target class
        # to check via its reflection.
        reflection = object.class.reflect_on_association(association)
        label = if reflection && !reflection.polymorphic? && association_name_matches_model?(reflection)
          t("activerecord.models.#{reflection.klass.model_name.i18n_key}.one",
              default: reflection.klass.model_name.human)
        else
          t("activerecord.attributes.#{object.model_name.i18n_key}.#{association}",
            default: association.to_s.humanize)
        end
        text = t('show.unassigned', model: label)
        content_tag(:div, class: "row mb-2") do
          content_tag(:div, label, class: "col-4 col-form-label text-muted")
          content_tag(:div, text, class: "col-8")
        end
      end
    else
      # Invalid association
      label = t("activerecord.attributes.#{object.model_name.i18n_key}.#{association}", 
        default: association.to_s.humanize)
      text = t('show.invalid', model: association.to_s)
      content_tag(:div, class: "row mb-2") do
        content_tag(:div, label, class: "col-4 col-form-label text-muted")
        content_tag(:div, text, class: "col-8")
      end
    end
  end

  # Whether a non-polymorphic association's own name already denotes its
  # target model (e.g. :discipline -> Discipline, :documents -> Document)
  # rather than naming a distinct role within that model (e.g. :parent,
  # self-referential on Tag; :feeder on a Circuit). show_association uses
  # this to decide whether to reuse the target model's own translated name
  # - already present for every model, so one source of truth - instead of
  # requiring a second, redundant attributes.<model>.<association> key
  # that would just repeat it. Only called for non-polymorphic
  # associations - there's no single target class to compare a
  # polymorphic association's name against.
  def association_name_matches_model?(reflection)
    element = reflection.klass.model_name.element
    expected = reflection.collection? ? element.pluralize : element
    reflection.name.to_s == expected
  end

  # Blank values show a dash, except associations (which show their own
  # unassigned text) and booleans (where nil shows as false).
  def index_attribute(record, attr, type: :string, **options)
    value = record.send(attr)
    return "-" if value.blank? && !%i[association association_label boolean].include?(type)

    case type
    when :association
      index_link(action: :show, record: value)
    when :association_label
      # Plain label, no link - for an association whose own #show page
      # isn't something the viewer should (or even can) navigate to from
      # here, e.g. current_stage (Workflows::Stage's show page belongs to
      # the workflow-catalog admin UI, gated separately - see
      # docs/ROLES_AND_PERMISSIONS.md's Workflow/ComplianceStrategy
      # section).
      value&.label || I18n.t("index.unassigned")
    when :string
      highlight_search(value, attr)
    when :enum, :integer
      value
    when :text
      content_tag(:span, title: value) do
        highlight_search(truncate(strip_tags(value.to_s), length: 20), attr)
      end
    when :jsonb
      # A full vanilla-jsoneditor instance per row isn't practical in an
      # index table (see ViewHelper#show_attribute's :jsonb case for that
      # treatment) - a truncated text preview, same shape as :text above.
      text = value.present? ? value.to_json : ""
      content_tag(:span, title: text) do
        highlight_search(truncate(text, length: 20), attr)
      end
    when :enum_translated
      record.class.human_enum_name(attr, value)
    when :ip
      record.ip_rating
    when :decimal
      # Accepts the following options:
      # :scale - if present it sets the decimal places to match the db, defaults to 2 if not provided.
      # :precision is ignored for display purposes
      # :units - string
      # :si - if true will display units with SI prefix and scale the number
      scale = options.delete(:scale) || 2
      units = options.delete(:units)
      si = options.delete(:si)
      if units.present? 
        if si
          format_number(value.to_d, precision: scale, significant: false, units: units)
        else
          [value.to_d, units].join(' ')
        end
      else
        number_to_human(value.to_d, precision: scale, significant: false)
      end
    when :float
      # Accepts the following options:
      # :precision is significant digits, defaults to 4
      # :units, string
      # :si - if true will display units with SI prefix and scale the number
      precision = options.delete(:precision) || 4
      units = options.delete(:units)
      si = options.delete(:si)
      if units.present? 
        if si
          format_number(value.to_f, precision: precision, significant: true, units: units)
        else
          [value.to_f, units].join(' ')
        end
      else
        number_to_human(value.to_f, precision: precision, significant: true)
      end
    when :boolean
      boolean_icon(value)
    when :date
      I18n.l value.to_date, format: :short
    when :datetime, :time, :timestamp
      I18n.l value, format: :short
    when :class
      value.safe_constantize.model_name.human
    end
  end

  # Wraps matches of the index search term for attr (the ransack
  # "#{attr}_cont" param) in <mark>. Returns text unchanged when no term is
  # in play. text is escaped first, so a value containing html displays as
  # it would without a search.
  def highlight_search(text, attr)
    term = params.dig(:q, "#{attr}_cont")
    return text if term.blank?

    highlight(ERB::Util.html_escape(text.to_s), term)
  end

  # Stand alone version of boolean attribute
  def boolean_icon(value, true_label: "Yes", false_label: "No")
    if value
      content_tag(:span,
        class: "text-success",
        title: true_label,
        aria: { label: true_label }) do
          safe_join([
            bs_icon("check-circle-fill"),
            content_tag(:span, true_label, class: "visually-hidden")
          ])
        end
    else
      content_tag(:span,
        class: "text-muted",
        title: false_label,
        aria: { label: false_label }) do
          safe_join([
            bs_icon("x-circle"),
            content_tag(:span, false_label, class: "visually-hidden")
          ])
        end
    end
  end

  def form_field(form, attr, type: :string, label_cols: 4, control_cols: 8, **options)

    field = case type
    when :string
      form.text_field(attr, class: "form-control", 
        label_col: "col-sm-#{label_cols}", control_col: "col-sm-#{control_cols}", **options)

    when :text
      form.text_area(attr, class: "form-control", rows: 3, layout: :vertical, **options)

    when :number
      # include range, step and optional units in options
      units = options.delete(:units)
      form.number_field(attr, class: "form-control", 
        label_col: "col-sm-#{label_cols}", control_col: "col-sm-#{control_cols}", append: units, **options)

    when :select
      # expects :collection in options
      collection = options.delete(:collection) || []
      # expects :required in options
      blank = options.delete(:required) ? t("form.required") : t("form.optional")
      form.select(attr, collection, { include_blank: blank }, 
        label_col: "col-sm-#{label_cols}", control_col: "col-sm-#{control_cols}", class: "form-select", **options)

    when :tom_select
      # Enhanced <select> via the generic Stimulus controller - see
      # app/javascript/controllers/tom_select_controller.js for the full
      # data-tom-select-* attribute API.
      #
      # Local mode (like :select above): pass :collection, nothing else -
      # Tom Select just adds type-ahead/search over the rendered options.
      #
      # Remote mode: pass :url (a JSON search endpoint) and :initial_option
      # instead of :collection. :initial_option is a single [label, value]
      # pair for the field's current value (nil/omitted for a blank field) -
      # the only option ever rendered server-side. Everything else is
      # fetched from :url as the user types, and Tom Select writes the
      # chosen result back into the real <select> on selection, so the form
      # still submits normally. :label_field, :value_field, :search_field,
      # :display_fields and :params are passed straight through to the
      # controller's own data attributes when given. :include_blank
      # overrides the default required/optional blank-option wording, for
      # callers where neither fits (e.g. an association picker's "None").
      required = options.delete(:required)
      blank = options.delete(:include_blank) || (required ? t("form.required") : t("form.optional"))
      tom_select_data = { controller: "tom-select" }
      if (url = options.delete(:url))
        tom_select_data[:tom_select_url_value] = url
        collection = [options.delete(:initial_option)].compact
      else
        collection = options.delete(:collection) || []
      end
      %i[label_field value_field search_field display_fields params].each do |key|
        if (value = options.delete(key))
          tom_select_data[:"tom_select_#{key}_value"] = value
        end
      end
      form.select(attr, collection, { include_blank: blank },
        label_col: "col-sm-#{label_cols}", control_col: "col-sm-#{control_cols}",
        class: "form-select", data: tom_select_data, **options)

    when :enum
      # expects :required in options
      blank = options.delete(:required) ? t("form.required") : t("form.optional")
      values = form.object.class.send(attr.to_s.pluralize).keys
      collection = values.map { |v| [v, v] }
      form.select(attr, collection, { include_blank: blank }, class: "form-select", **options)

    when :enum_translated
      # expects :required in options
      blank = options.delete(:required) ? t("form.required") : t("form.optional")
      values = form.object.class.send(attr.to_s.pluralize).keys
      collection = values.map { |v| [form.object.class.human_enum_name(attr, v), v] }
      form.select(attr, collection, { include_blank: blank },
        label_col: "col-sm-#{label_cols}", control_col: "col-sm-#{control_cols}", class: "form-select", **options)

    when :boolean
      form.form_group(attr, label: { text: form.object.class.human_attribute_name(attr) }) do
        content_tag(:div, class: "d-flex align-items-center") do
          form.check_box(attr, skip_label: true)
        end
      end

    when :colour, :color
      form.color_field(attr, class: "form-control",
        label_col: "col-sm-#{label_cols}", control_col: "col-sm-#{control_cols}", **options)

    when :jsonb
      # Mounts a vanilla-jsoneditor tree/code editor (see
      # app/javascript/controllers/json_editor_controller.js) over a hidden
      # field, so the submitted param is JSON text, parsed by the model (see
      # JsonbTextInput). Text that failed to parse is still a String here,
      # and is shown again as typed.
      value = form.object.send(attr)
      json_text = if value.is_a?(String) then value
                  elsif value.present? then value.to_json
                  else "{}"
                  end
      form.form_group(attr,
          label: { text: form.object.class.human_attribute_name(attr) },
          label_col: "col-sm-#{label_cols}", control_col: "col-sm-#{control_cols}") do
        content_tag(:div, data: { controller: "json-editor" }) do
          safe_join([
            content_tag(:div, "", class: "border rounded", style: "min-height: 300px;",
              data: { json_editor_target: "container" }),
            form.hidden_field(attr, value: json_text, data: { json_editor_target: "input" })
          ])
        end
      end

    else
      raise ArgumentError, "Unknown field type: #{type}"
    end

    content_tag(:div, class: "row mb-1") do
      content_tag(:div, field)
    end
  end

  def form_tag_prefix_element(schema, key, selected, label_cols: 4, value_cols: 8, required: false, data_update: true)
    label = t("activerecord.attributes.tag.prefix_parts.#{key}", default: key.to_s.humanize)
    options = schema[key].map do |option, value| 
      text = [option, t("activerecord.attributes.tag.prefix_parts.#{key.to_s.pluralize}.#{option}", default: value)].join(": ")
      [text, option]
    end
    blank = required ? t("form.required") : t("form.optional")
    if data_update
      field = select_tag(key, options_for_select(options, selected), 
          { include_blank: blank, class: "form-select", 
          data: { action: "change->tag-prefix#updatePrefix", tag_prefix_target: key.to_s.camelize(:lower) } })
    else
      field = select_tag(key, options_for_select(options, selected), 
          { include_blank: blank, class: "form-select" } )
    end
    content_tag(:div, class: "row mb-2") do
      content_tag(:div, label, class: "col-#{label_cols} col-form-label text-muted") +
      content_tag(:div, field, class: "col-#{value_cols}")
    end
  end

  # Wraps an index table so a wide one scrolls horizontally within its own
  # card instead of the whole page - Bootstrap's table-responsive only
  # works as a wrapping element around the table, not as a class on the
  # table itself (see issue #28). One shared helper, rather than a
  # hand-written div in every index view, so any later change to the
  # wrapping behavior (e.g. a max-height for vertical scroll too) is made
  # once for every caller.
  def table_responsive(&block)
    content_tag(:div, class: "table-responsive", &block)
  end

end