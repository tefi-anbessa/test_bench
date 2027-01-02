# frozen_string_literal: true

module NavigationHelper
  ACTION_CONFIG = {
    delete: {
      bs_color: "danger",
      bs_icon: "trash"
    },
    delete_tagable: {
      bs_color: "danger",
      bs_icon: "trash"
    },
    edit: {
      bs_color: "warning",
      bs_icon: "pencil-square"
    },
    edit_tagable: {
      bs_color: "warning",
      bs_icon: "pencil-square"
    },
    new: {
      bs_color: "primary",
      bs_icon: "plus-square-fill"
    },
    import: {
      bs_color: "primary",
      bs_icon: "file-earmark-arrow-up"
    },
    export: {
      bs_color: "primary",
      bs_icon: "file-earmark-arrow-down"
    },
    copy_tagable: {
      bs_color: "primary",
      bs_icon: "files"
    },
    copy: {
      bs_color: "primary",
      bs_icon: "files"
    },
    copy_bulk: {
      bs_color: "primary",
      bs_icon: "files"
    },
    link: {
      bs_color: "primary",
      bs_icon: "link"
    },
    show: {
      bs_color: "info",
      bs_icon: "eye"
    },
    show_tagable: {
      bs_color: "info",
      bs_icon: "eye"
    },
    show_project: {
      bs_color: "info",
      bs_icon: "layers"
    },
    show_discipline: {
      bs_color: "info",
      bs_icon: "collection"
    },
    show_tag: {
      bs_color: "info",
      bs_icon: "tag"
    },
    show_document: {
      bs_color: "info",
      bs_icon: "file"
    },
    previous: {
      bs_color: "secondary",
      bs_icon: "box-arrow-in-left"
    },
    previous_tagable: {
      bs_color: "secondary",
      bs_icon: "box-arrow-in-left"
    },
    next: {
      bs_color: "secondary",
      bs_icon: "box-arrow-in-right"
    },
    next_tagable: {
      bs_color: "secondary",
      bs_icon: "box-arrow-in-right"
    },
    down: {
      bs_color: "info",
      bs_icon: "box-arrow-in-down-right"
    },
    up: {
      bs_color: "info",
      bs_icon: "box-arrow-in-up-left"
    },
    index_link: {
      bs_color: "info",
      bs_icon: "eye"
    },
    index: {
      bs_color: "info",
      bs_icon: "list-columns-reverse"
    },
    index_project: {
      bs_color: "info",
      bs_icon: "layers"
    },
    index_discipline: {
      bs_color: "info",
      bs_icon: "collection"
    },
    children: {
      bs_color: "info",
      bs_icon: "diagram-3-fill"
    },
    restore: {
      bs_color: "success",
      bs_icon: "arrow-counterclockwise"
    },
    advance: {
      bs_color: "success",
      bs_icon: "arrow-right-circle-fill"
    },
    reject: {
      bs_color: "warning",
      bs_icon: "x-circle-fill"
    },
    clear: {
      bs_color: "secondary",
      bs_icon: "x-circle"
    }
  }.freeze

  # label: lets a caller override the derived text entirely - needed for
  # :advance/:reject, whose wording is specific to the call site (e.g.
  # "Request Approved" on ChangeManagement::Request#show) rather than
  # derivable from record/model_name the way :new's label is.
  # icon_link: when icon_only, Bootstrap's .icon-link utility class is
  # added by default, switching the button to inline-flex sized to its
  # icon alone rather than the standard .btn line-height box. Set false
  # to keep the plain .btn box model instead, for visual alignment with
  # a sibling <button> (e.g. a search submit button) of the same size.
  def nav_button(action:, path: nil, record: nil, icon_only: false, icon_link: true, label: nil, help_text: nil)
    config = ACTION_CONFIG[action] || {}

    path ||=
      case action
      when :show, :show_project, :show_discipline, :show_tag, :show_document, 
        :down, :up, :previous, :next, :delete, :index_link
        tagable_or_record_path(record)
      when :edit
        edit_polymorphic_path(record)
      when :show_tagable, :delete_tagable, :previous_tagable, :next_tagable
        record.present? ? tag_tagable_path(record.tag) : nil
      when :edit_tagable
        record.present? ? edit_tag_tagable_path(record.tag) : nil
      else
        path
      end

    label ||=
      case action
      when :new
        I18n.t("actions.new")
      when :copy_tagable, :copy, :copy_bulk
        verb_and_model_label(I18n.t("actions.copy"), record)
      when :advance, :reject
        I18n.t("actions.#{action}")
      when :link
        I18n.t("actions.link", resource: record.present? ? 
        I18n.t("activerecord.models.#{record.model_name.i18n_key}.one", default: record.model_name.human) : 
        I18n.t("show.resource"))
      when :edit
        I18n.t("actions.edit")
      when :delete, :delete_tagable
        I18n.t("actions.delete")
      when :restore
        I18n.t("actions.restore")
      when :previous, :next, :show, :index, :import, :export, :clear
        I18n.t("actions.#{action}")
      when :show_tagable, :edit_tagable, :previous_tagable, :next_tagable
        I18n.t("actions.#{action.to_s.sub('_tagable', '')}")
      when :up, :down
        I18n.t("actions.#{action}", model: record.present? ? 
        I18n.t("activerecord.models.#{record.model_name.i18n_key}.one", default: record.model_name.human) : 
        I18n.t("show.resource"))
      when :index_link
        record.try(:label)
      when :index_discipline
        [record.discipline.label, I18n.t("actions.index")].join (" ")
      when :index_project
        [record.project.label, I18n.t("actions.index")].join (" ")
      when :show_discipline
        record.name
      when :show_project
        record.label
      end

    help_text ||=
      case action
      when :new
        verb_and_model_label(I18n.t("actions.new"), record)
      when :copy_tagable, :copy, :copy_bulk
        verb_and_model_label(I18n.t("actions.copy"), record)
      when :import, :export
        verb_and_model_label(I18n.t("actions.#{action}"), record)
      when :index, :index_discipline, :index_project
        [record.present? ? I18n.t("activerecord.models.#{record.model_name.i18n_key}.other") : '', I18n.t("actions.index")].join(" ")
      when :index_link
        [I18n.t("actions.show"), label].join(" ")
      when :show_project
        [I18n.t("actions.show"), record.code].join(" ")
      when :show_discipline
        [I18n.t("actions.show"), record.name].join(" ")
      when :show_tagable, :edit_tagable, :delete_tagable, :previous_tagable, :next_tagable
        record.present? ? 
          [I18n.t("actions.#{action.to_s.sub('_tagable', '')}"), record&.class.model_name.human].join(" ") :
          I18n.t("actions.#{action.to_s.sub('_tagable', '')}")

      else
        if record
          [label, record.try(:label)].compact.join(" ")
        else
          label
        end
      end

    nav_button_html(
      action: action,
      path: path,
      label: label,
      help_text: help_text,
      bs_color: config[:bs_color],
      bs_icon: config[:bs_icon],
      icon_only: icon_only,
      icon_link: icon_link,
      bs_size: "sm"
    )
  end

  # Shared by :new and :copy_tagable/:copy/:copy_bulk's own label and
  # help_text defaults, so a caller overriding one (e.g. a shorter label
  # for a header button with no room to spare) doesn't also shrink the
  # other - help_text keeps the full "<verb> <model>" wording regardless
  # of what the visible label ends up being.
  def verb_and_model_label(verb, record)
    [verb, record.present? ? I18n.t("activerecord.models.#{record.model_name.i18n_key}.one") : ''].join(" ")
  end

  # Index-page Import entry point - see .claude/plans/copy-facility.md's
  # "UI - Import entry point". Import (from a file) and bulk copy (from
  # another project) are functionally distinct (separate controllers/
  # actions/routes/policies - this helper doesn't change that), but a
  # model with both available shows one "Import" button, not two -
  # choosing between them is a dropdown, not a second button. A model
  # with only one of the two methods wired up still gets the plain
  # single button it always has (no one-item dropdown); nil/nil renders
  # nothing, the same as either policy failing today.
  def import_button(import_path: nil, copy_path: nil, record: nil)
    return nav_button(action: :import, path: import_path, record: record) if import_path && copy_path.nil?
    return nav_button(action: :copy_tagable, path: copy_path, record: record, label: I18n.t("actions.copy")) if copy_path && import_path.nil?
    return nil if import_path.nil? && copy_path.nil?

    config = ACTION_CONFIG[:import]
    label = I18n.t("actions.import")
    help_text = verb_and_model_label(label, record)
    content_tag(:div, class: "dropdown d-inline-block") do
      safe_join([
        content_tag(:button, type: "button",
          class: "mb-1 btn btn-sm btn-outline-#{config[:bs_color]} dropdown-toggle",
          data: { bs_toggle: "dropdown" },
          aria: { expanded: "false", label: help_text },
          title: help_text) { button_face(config[:bs_icon], label, false) },
        content_tag(:ul, class: "dropdown-menu dropdown-menu-end") do
          safe_join([
            content_tag(:li, link_to(I18n.t("actions.import_from_file"), import_path, class: "dropdown-item")),
            content_tag(:li, link_to(I18n.t("actions.import_from_project"), copy_path, class: "dropdown-item"))
          ])
        end
      ])
    end
  end

  # Export button for an index. path_for takes a group_by key (nil for one
  # sheet) and returns that export's path. A model with group-by columns
  # (Exportable.export_group_by_keys) gets a drop-down: one sheet, or one
  # sheet per value of each column.
  def export_button(record:, path_for:)
    group_by_keys = record.class.export_group_by_keys
    return nav_button(action: :export, path: path_for.call(nil), record: record) if group_by_keys.empty?

    config = ACTION_CONFIG[:export]
    label = I18n.t("actions.export")
    help_text = verb_and_model_label(label, record)
    items = [content_tag(:li, link_to(I18n.t("exports.menu.one_sheet"), path_for.call(nil), class: "dropdown-item"))]
    group_by_keys.each do |key|
      text = I18n.t("exports.menu.group_by", column: record.class.human_attribute_name(key))
      items << content_tag(:li, link_to(text, path_for.call(key), class: "dropdown-item"))
    end
    content_tag(:div, class: "dropdown d-inline-block") do
      safe_join([
        content_tag(:button, type: "button",
          class: "mb-1 btn btn-sm btn-outline-#{config[:bs_color]} dropdown-toggle",
          data: { bs_toggle: "dropdown" },
          aria: { expanded: "false", label: help_text },
          title: help_text) { button_face(config[:bs_icon], label, false) },
        content_tag(:ul, class: "dropdown-menu dropdown-menu-end") { safe_join(items) }
      ])
    end
  end

  def nav_button_html(action:, path:, label:, help_text:,
                      bs_color:, bs_icon:, icon_only:, bs_size:, icon_link: true)
    disabled = path.nil?
    classes = [
      "mb-1",
      "btn",
      "btn-#{bs_size}",
      "btn-outline-#{bs_color}",
      ("icon-link" if icon_only && icon_link),
      ("disabled" if disabled)
    ].compact.join(" ")

    if disabled
      return content_tag :button,
        class: classes,
        disabled: true,
        title: help_text,
        aria: { label: help_text, disabled: true } do
          button_face(bs_icon, label, icon_only)
        end
    end
    case action
    when :delete, :delete_tagable
      button_to path,
        method: :delete,
        class: classes,
        form: { class: "d-inline" },
        data: { turbo_confirm: [help_text, t('actions.delete_sure')].join(". ") },
        title: help_text,
        aria: { label: help_text } do
        button_face(bs_icon, label, icon_only)
      end
    when :restore
      button_to path,
        method: :post,
        class: classes,
        form: { class: "d-inline" },
        data: { turbo_confirm: [help_text, t('actions.restore_sure')].join(". ") },
        title: help_text,
        aria: { label: help_text } do
        button_face(bs_icon, label, icon_only)
      end
    when :reject
      button_to path,
        method: :post,
        class: classes,
        form: { class: "d-inline" },
        data: { turbo_confirm: [help_text, t('actions.reject_sure')].join(". ") },
        title: help_text,
        aria: { label: help_text } do
        button_face(bs_icon, label, icon_only)
      end
    else
      link_to path,
        class: classes,
        title: help_text,
        aria: { label: help_text } do
          button_face(bs_icon, label, icon_only)
        end
    end
  end

  def button_face(icon, label, icon_only = false)
    if icon_only
      bs_icon(icon)
    else
      safe_join([
        bs_icon(icon),
        content_tag(:span, label, class: "d-none d-lg-inline ms-1")
      ])
    end
  end

  # Submit button for a ransack search form, with a translated hover title.
  def search_button(form, classes: "btn btn-outline-primary btn-sm mb-1")
    help_text = t('actions.search')
    form.button(type: :submit, class: classes, title: help_text, aria: { label: help_text }) do
      bs_icon('search')
    end
  end

  # Selector for a ransack search on an enum, filtering on the stored value
  # (<attr>_eq). The blank option shows the attribute name, like the
  # placeholder on a text search field; ransack ignores a blank value.
  def enum_search_select(form, model_class, attr)
    form.select :"#{attr}_eq",
      model_class.enum_search_options(attr),
      { include_blank: model_class.human_attribute_name(attr) },
      class: "search_field", aria: { label: model_class.human_attribute_name(attr) }
  end

  # Selector for a ransack search on a record's association, filtering on
  # the associated record's value attribute (<attr>_<value>_eq), which must
  # be ransackable on the associated model. records is the choice list,
  # labelled by label. The blank option shows the associated model's name.
  def association_search_select(form, model_class, attr, records, value: :id, label: :label)
    prompt = model_class.reflect_on_association(attr).klass.model_name.human
    form.select :"#{attr}_#{value}_eq",
      records.map { |record| [record.public_send(label), record.public_send(value)] },
      { include_blank: prompt },
      class: "search_field", aria: { label: prompt }
  end

  # Use nav_link for show links only, no content actions. Returns nothing for nil record.
  def nav_link(action:, record: nil, icon_only: false, **opts)
    config = ACTION_CONFIG[action] || {}
    text = record.present? ?
      [t("actions.jump_to", model: record&.model_name.human), record.label].join(": ") :
      t("index.unassigned")
    classes = [
      "btn",
      "btn-sm",
      "btn-outline-#{config[:bs_color]}",
      ("icon-link" if icon_only)
    ].compact.join(" ")

    if record.present?
      content_tag(:div, class: "row mb-1") do
        link_to tagable_or_record_path(record),
          class: classes,
          aria: { label: text },
          title: text do
            button_face(config[:bs_icon], text, icon_only)
          end
      end
    end
  end

  # Use index_link for links from index views. The helper shows a minimal label outside the icon button for compactness.
  def index_link(action:, path: nil, record: nil, **opts)
    config = ACTION_CONFIG[action] || {}
    
    case action
    when :new, :link
      label =
          record.present? ? 
          I18n.t("activerecord.models.#{record.model_name.i18n_key}.one") : 
          I18n.t("show.resource")
      help_text = [I18n.t("actions.#{action}", default: action.to_s), label].join(" ")
    when :edit
      label = [I18n.t("actions.edit"), record&.try(:label)].join(" ")
      help_text = label
    when :delete
      label = [I18n.t("actions.delete"), record&.try(:label)].join(" ")
      help_text = label
    when :show, :previous, :next, :show_tag, :show_document
      label = record&.try(:label)
      help_text = label
      path = tagable_or_record_path(record)
    when :up, :down
      label = I18n.t("activerecord.models.#{record&.model_name.i18n_key}.one", default: action.to_s)
      help_text = [I18n.t("actions.#{action}", default: action.to_s), label].join(" ")
      path = tagable_or_record_path(record)
    when :show_discipline
      label = record&.try(name)
      help_text = [I18n.t("actions.#{action}", default: action.to_s.capitalize), label].join(": ")
      path = record
    when :show_project
      label = record&.try(code)
      help_text = [I18n.t("actions.#{action}", default: action.to_s.capitalize), label].join(": ")
      path = record
    when :children
      label = opts[:count]
      help_text = [I18n.t("actions.#{action}", default: action.to_s.capitalize), label].join(": ")
    else
      label = record&.try(:label)
      help_text = label
    end

    if path.present?
      index_link_html(path: path, label: label, help_text: help_text, bs_icon: config[:bs_icon], bs_color: config[:bs_color])
    else
      content_tag(:span, I18n.t("index.unassigned"))
    end
  end

  def index_link_html(path:, label:, help_text:, bs_icon:, bs_color: "secondary")
    disabled = path.nil?

    classes = [
      "icon-link",
      "link-#{bs_color}",
      "link-offset-0",
      "link-underline-opacity-0",
      "link-underline-opacity-0-hover",
      "text-decoration-none",
      "px-1",
      "rounded",
      ("disabled" if disabled)
    ].compact.join(" ")

    content = safe_join([
      bs_icon(bs_icon),
      content_tag(:span, label, class: "ms-1")
    ])

    if disabled
      content_tag :span,
        content,
        class: classes,
        title: help_text,
        aria: { label: help_text, disabled: true }
    else
      link_to path,
        class: classes,
        title: help_text,
        aria: { label: help_text } do
          content
        end
    end
  end

  # A tagable record can exist with no tag (e.g. seeded/imported data, or a tag
  # deleted independently of its tagable) - there is no route to it in that
  # case, so nil is returned and callers must handle that as "no link".
  #
  # For a non-tagable record, the path is built explicitly from
  # record.model_name.singular_route_key + record.id, rather than handing
  # the bare record to link_to and letting Rails' own polymorphic
  # resolution infer the route from it (same reasoning as
  # member_action_path_for below) - that inference branches on
  # #persisted?, which is false for a PaperTrailHistory#snapshot_as_of
  # snapshot (reify(dup: true)) even though it carries the original row's
  # real id, so it was resolving to the collection/index path - which
  # doesn't even exist unnested for a :project-nested-only resource like
  # ChangeManagement::Request - instead of the show path.
  def tagable_or_record_path(record)
    return nil if record.blank?
    if record.class.respond_to?(:name) && Tag.safe_tagable_types.include?(record.class.name)
      return record.tag.present? ? tag_tagable_path(record.tag) : nil
    end
    public_send("#{record.model_name.singular_route_key}_path", record.id)
  end

  # record may be a live record or a historical snapshot (from
  # PaperTrailHistory#snapshot_as_of) - reify preserves the original row's
  # id, so either way this resolves to the same record's routes.
  def version_path_for(record, version)
    if tagable_record?(record)
      record.tag.present? ? version_tag_tagable_path(record.tag, version_id: version.id) : nil
    else
      member_action_path_for("version", record, version)
    end
  end

  def restore_version_path_for(record, version)
    if tagable_record?(record)
      record.tag.present? ? restore_version_tag_tagable_path(record.tag, version_id: version.id) : nil
    else
      member_action_path_for("restore_version", record, version)
    end
  end

  private

    def tagable_record?(record)
      record.present? && record.class.respond_to?(:name) &&
        Tag.safe_tagable_types.include?(record.class.name)
    end

    # polymorphic_path(record, action: ...) can't be used for
    # show_version/restore_version - ActionDispatch::Routing::PolymorphicRoutes
    # always builds the *plural* route-key-based helper name for any
    # action other than "new" (see HelperMethodBuilder.build in Rails'
    # own polymorphic_routes.rb: singular only when action.to_s == "new"),
    # but every show_version/restore_version route in this app (added via
    # a `member do ... end` block, e.g. config/routes.rb's `resources
    # :tags do member do ... as: :restore_version end end`) is named
    # using the model's *singular* route key instead - restore_version_tag,
    # never restore_version_tags. That mismatch silently never raised
    # until a genuinely historical version was viewed (the only case
    # that renders this link at all) for any PaperTrail-enabled model,
    # since ActionController::TestCase doesn't render views by default.
    # Build and call the correctly (singular-)named helper directly
    # instead of going through polymorphic_path at all.
    def member_action_path_for(action, record, version)
      public_send("#{action}_#{record.model_name.singular_route_key}_path", record, version_id: version.id)
    end
end
