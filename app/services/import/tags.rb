# app/services/import/tags.rb
module Import
  # Tag plugin for the import framework - see Import::Base for what's
  # generic. Resolved by Import::Base.registered("tags") via naming
  # convention - see Import::Base.
  class Tags < Base
    def model_class
      Tag
    end

    def permitted_attributes
      Tag::IMPORTABLE_ATTRIBUTES
    end

    def column_definitions
      definitions = [
        ColumnDefinition.new(key: :full_tag, label: "Tag Number", aliases: ["Instrument Tag", "Tag No"]),
        ColumnDefinition.new(key: :prefix, label: "Prefix"),
        ColumnDefinition.new(key: :serial, label: "Serial", coercer: ->(value) { value.to_s.strip.presence&.to_i }),
        ColumnDefinition.new(key: :suffix, label: "Suffix"),
        ColumnDefinition.new(key: :service, label: "Service"),
        ColumnDefinition.new(key: :location, label: "Location"),
        ColumnDefinition.new(key: :notes, label: "Notes"),
        ColumnDefinition.new(key: :stage, label: "Stage", coercer: ->(value) { value.to_s.strip.presence&.to_i }),
        ColumnDefinition.new(key: :tagable_type, label: "Type", aliases: ["Tagable Type"]),
        ColumnDefinition.new(key: :parent, label: "Parent Tag")
      ]
      # Only a project-wide import (no discipline fixed via the URL, and none
      # chosen for the whole batch) needs a discipline column to map at all.
      definitions << ColumnDefinition.new(key: :discipline, label: "Discipline", aliases: ["Disc"]) if context[:discipline].nil?
      definitions
    end

    # A combined "Tag Number" column (e.g. "PT-0001.A", in any presentation -
    # see Tag.parse_parts) decomposes into prefix/serial/suffix - mutually
    # exclusive with mapping those directly, and doesn't override them if
    # both were somehow mapped.
    def post_process_attributes(attrs)
      return attrs unless attrs.key?(:full_tag)

      parts = Tag.parse_parts(attrs.delete(:full_tag))
      if parts
        attrs[:prefix] ||= parts[:prefix]
        attrs[:serial] ||= parts[:serial]
        attrs[:suffix] ||= parts[:suffix]
      end
      attrs
    end

    def resolve_foreign_keys(row, context:)
      resolve_discipline!(row, context)
      resolve_tagable_type!(row)
      resolve_location!(row, context)
    end

    def deferred_reference_attribute
      :parent_id
    end

    # The tag qualified by its discipline code, in the project's
    # presentation ("E-PT-0001.A" - see #qualified_reference).
    def natural_key_for(row)
      discipline = discipline_cache[row.attributes[:discipline_id]]
      attrs = row.attributes
      return nil unless discipline && attrs[:prefix].present? && attrs[:serial].present?
      qualified_reference(discipline.code, attrs[:prefix], attrs[:serial], attrs[:suffix])
    end

    # Accepts a bare tag, one qualified by discipline ("E-PT0001A" - valid
    # across disciplines within one project, see
    # Tag#prevent_cross_project_reference which only checks project), or the
    # full long_label, in any tag presentation (see Tag.parse_reference). It's
    # rewritten in the same form as #natural_key_for - a bare reference takes
    # the *referencing* row's own resolved discipline - so
    # Import::DeferredReferences' in-batch index can match it;
    # DeferredReferences itself has no notion of "same discipline as the
    # referencing row" to do this qualification with. A value that doesn't
    # parse is passed on as given, so its "not found" error shows it.
    def reference_for(row)
      raw = row.attributes[:parent]
      return nil if raw.blank?

      value = raw.to_s.strip
      parts = Tag.parse_reference(value, context[:project])
      return value unless parts

      code = parts[:discipline_code] || discipline_cache[row.attributes[:discipline_id]]&.code
      return value unless code
      qualified_reference(code, parts[:prefix], parts[:serial], parts[:suffix])
    end

    # By the time this runs, raw_reference is qualified by #reference_for
    # whenever it could be parsed.
    def resolve_persisted_reference(raw_reference, _row)
      parts = Tag.parse_reference(raw_reference, context[:project])
      return nil unless parts&.dig(:discipline_code)

      Tag.joins(discipline: :project)
        .where(projects: { id: context[:project].id }, disciplines: { code: parts[:discipline_code] })
        .find_by(full_tag: parts[:full_tag])
    end

    def authorize!(rows, pundit_user:)
      discipline_ids = rows.filter_map { |row| row.attributes[:discipline_id] }.uniq
      discipline_ids.each do |discipline_id|
        discipline = discipline_cache[discipline_id]
        next unless discipline
        unless TagPolicy.new(pundit_user, discipline.tags.build).create?
          raise Pundit::NotAuthorizedError, "not allowed to import tags into #{discipline.long_label}"
        end
      end
    end

    private

    def resolve_discipline!(row, context)
      if context[:discipline]
        row.attributes.delete(:discipline)
        row.attributes[:discipline_id] = context[:discipline].id
        return
      end

      value = row.attributes.delete(:discipline)
      if value.blank?
        row.add_resolution_error("No discipline could be determined for this row - map a discipline column, or choose a single discipline for this import")
        return
      end

      discipline = find_discipline(context[:project], value)
      if discipline
        row.attributes[:discipline_id] = discipline.id
        discipline_cache[discipline.id] = discipline
      else
        row.add_resolution_error("Discipline '#{value}' not found in this project")
      end
    end

    def resolve_tagable_type!(row)
      value = row.attributes[:tagable_type]
      return if value.blank?

      matched = Tag.safe_tagable_types.find do |type|
        type.casecmp?(value.to_s.strip) || type.demodulize.casecmp?(value.to_s.strip)
      end

      if matched
        row.attributes[:tagable_type] = matched
      else
        row.add_resolution_error("Unknown type '#{value}' - expected one of #{Tag.safe_tagable_types.map(&:demodulize).join(', ')}")
      end
    end

    # A Location column holds the location's name (its label, as a
    # spreadsheet export writes it), unique within the project.
    def resolve_location!(row, context)
      return unless row.attributes.key?(:location)

      name = row.attributes.delete(:location).to_s.strip
      return if name.empty?

      location = Location.find_by(project: context[:project], name: name)
      if location
        row.attributes[:location_id] = location.id
      else
        row.add_resolution_error(I18n.t("import.location_not_found", name: name))
      end
    end

    def find_discipline(project, value)
      code_or_name = value.to_s.strip
      return nil if code_or_name.blank?
      project.disciplines.find_by(code: code_or_name) || project.disciplines.find_by(name: code_or_name)
    end

    def qualified_reference(discipline_code, prefix, serial, suffix)
      project = context[:project]
      project.chain_label(discipline_code, project.tag_label(prefix.to_s.upcase, serial, suffix.presence))
    end

    def discipline_cache
      @discipline_cache ||= {}.tap do |cache|
        cache[context[:discipline].id] = context[:discipline] if context[:discipline]
      end
    end
  end
end
