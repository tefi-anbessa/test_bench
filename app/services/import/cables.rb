# app/services/import/cables.rb
module Import
  # Cable plugin for the import framework - see Import::TagableBase for
  # what's generic to every tagable importer. Resolved by
  # Import::Base.registered("cables") via naming convention.
  #
  # Reads the columns a cable spreadsheet export writes (see
  # Cable#export_row):
  # - Cable Type: the cable type's code, matched within the import's
  #   discipline. Codes aren't unique, so the lowest-id match is used.
  # - From Type / To Type: a connection type's model name in any locale
  #   ("Circuit", "Load", ...) or its class name.
  # - From / To: the connected record's long label. A circuit is its
  #   switchboard's tag reference, the project's label separator, then
  #   "#NN"; a load is its demandable's tag reference. Either tag reference
  #   can be bare, discipline-qualified or a full long label (see
  #   Tag.parse_reference).
  # A type and its reference are given together or not at all.
  class Cables < TagableBase
    CONNECTION_ENDS = %i[from to].freeze

    def model_class
      ::Cable
    end

    def permitted_attributes
      ::Cable::IMPORTABLE_ATTRIBUTES + %i[from_type from_id to_type to_id]
    end

    def own_column_definitions
      [
        ColumnDefinition.new(key: :cable_type_code, label: "Cable Type", required: true, attribute: :cable_type,
          coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :route_length, label: "Route Length", coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :vertical_allowance, label: "Vertical Allowance",
          coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :termination_allowance, label: "Termination Allowance",
          coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :start_mark, label: "Start Mark"),
        ColumnDefinition.new(key: :end_mark, label: "End Mark"),
        ColumnDefinition.new(key: :from_type, label: "From Type", coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :from_reference, label: "From", attribute: :from,
          coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :to_type, label: "To Type", coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :to_reference, label: "To", attribute: :to,
          coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :notes, label: "Notes")
      ]
    end

    def resolve_foreign_keys(row, context:)
      super
      resolve_cable_type(row, context)
      CONNECTION_ENDS.each { |connection_end| resolve_connection(row, context, connection_end) }
    end

    # The discipline is passed explicitly because a new cable's tag isn't
    # saved yet - see Cable#creation_discipline.
    def build_record(attributes)
      model_class.new(attributes).tap { |cable| cable.creation_discipline = context[:discipline] }
    end

    private

    def resolve_cable_type(row, context)
      code = row.attributes.delete(:cable_type_code)
      return if code.nil?

      cable_type = CableType.where(discipline: context[:discipline], code: code).order(:id).first
      if cable_type
        row.attributes[:cable_type_id] = cable_type.id
      else
        row.add_resolution_error(I18n.t("import.cables.cable_type_not_found", code: code))
      end
    end

    def resolve_connection(row, context, connection_end)
      type_key = :"#{connection_end}_type"
      raw_type = row.attributes.delete(type_key)
      reference = row.attributes.delete(:"#{connection_end}_reference")
      return if raw_type.nil? && reference.nil?

      if raw_type.nil? || reference.nil?
        given, missing = raw_type.nil? ? [connection_end, type_key] : [type_key, connection_end]
        row.add_resolution_error(I18n.t("import.cables.connection_incomplete",
          given: model_class.human_attribute_name(given), missing: model_class.human_attribute_name(missing)))
        return
      end

      class_name = connection_class_names[normalize(raw_type)]
      unless class_name
        row.add_resolution_error(I18n.t("import.cables.connection_type_unknown",
          column: model_class.human_attribute_name(type_key), value: raw_type,
          types: ::Cable.safe_connection_types.map { |type| type.constantize.model_name.human }.join(", ")))
        return
      end

      record = class_name == "Electrical::Circuit" ? find_circuit(context, reference) : find_demand(context, reference)
      unless record
        row.add_resolution_error(I18n.t("import.cables.connection_not_found",
          model: class_name.constantize.model_name.human, reference: reference))
        return
      end

      if connected_in_file?(type_key, record)
        row.add_resolution_error(model_class.new.errors.full_message(:"#{connection_end}_id", I18n.t("errors.messages.taken")))
        return
      end

      row.attributes[type_key] = class_name
      row.attributes[:"#{connection_end}_id"] = record.id
    end

    # A record already connected by an earlier row of this file, at the same
    # end - Cable's own uniqueness validation only sees saved cables.
    def connected_in_file?(type_key, record)
      key = [type_key, record.class.name, record.id]
      return true if connections_in_file.include?(key)
      connections_in_file << key
      false
    end

    def connections_in_file
      @connections_in_file ||= Set.new
    end

    # A circuit's long label: its switchboard's tag reference, the label
    # separator, then "#" and the circuit's serial.
    def find_circuit(context, reference)
      match = reference.match(/\A(?<switchboard>.+?)#(?<serial>\d+)\z/)
      return nil unless match

      separator = context[:project].label_separator.to_s.strip
      switchboard_reference = match[:switchboard].sub(/\s*#{Regexp.escape(separator)}\s*\z/, "")
      tag = find_tag(context, switchboard_reference)
      return nil unless tag&.tagable_type == "Electrical::Switchboard" && tag.tagable

      tag.tagable.circuits.find_by(serial: match[:serial].to_i)
    end

    # A load is found through its demandable's tag.
    def find_demand(context, reference)
      tag = find_tag(context, reference)
      return nil unless tag&.tagable_id

      ::Electrical::Demand.find_by(demandable_type: tag.tagable_type, demandable_id: tag.tagable_id)
    end

    # { model name in any locale, or class name (normalized) => class name }
    # for every type a cable can connect to.
    def connection_class_names
      @connection_class_names ||= ::Cable.safe_connection_types.each_with_object({}) do |class_name, lookup|
        lookup[normalize(class_name)] = class_name
        I18n.available_locales.each do |locale|
          lookup[normalize(class_name.constantize.model_name.human(locale: locale))] = class_name
        end
      end
    end

    def normalize(text)
      text.to_s.strip.downcase
    end
  end
end
