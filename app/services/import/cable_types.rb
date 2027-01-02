# app/services/import/cable_types.rb
module Import
  # CableType plugin for the import framework - see Import::Base for what's
  # generic. Resolved by Import::Base.registered("cable_types") via naming
  # convention. Only ever reachable discipline-nested (see
  # .claude/plans/backload-copy-import.md's Part 2) - context[:discipline]
  # is always present, so unlike Import::Tags there's no project-wide,
  # per-row discipline column/resolution to support.
  #
  # The polymorphic detail subtype (CableType#detail - see
  # CableTypesController#after_build_hook) is NOT importable - its concrete
  # type is fixed by the destination discipline, not something a flat
  # spreadsheet row could reasonably choose, and its own fields have no
  # single consistent shape across Electrical::CableTypeDetail/
  # Instrument::CableTypeDetail. An imported row gets whatever blank detail
  # its own discipline builds (same as a plain, non-copy "new" cable type),
  # never detail attributes from the sheet.
  class CableTypes < Base
    def model_class
      CableType
    end

    def permitted_attributes
      CableType::IMPORTABLE_ATTRIBUTES
    end

    def column_definitions
      [
        # primary_role/construction/fire_protection are enums with
        # lowercase_with_underscores keys - normalizing case/spacing here
        # means "Power Distribution" or "core " from a real spreadsheet
        # still matches, rather than failing record validation with a raw
        # ArgumentError (same reasoning as
        # Import::Electrical::Motors#own_column_definitions).
        ColumnDefinition.new(key: :primary_role, label: "Primary Role", required: true,
          coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
        ColumnDefinition.new(key: :construction, label: "Construction", required: true,
          coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
        ColumnDefinition.new(key: :fire_protection, label: "Fire Protection",
          coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
        # conductor_material/armour/insulation/bedding/sheath's own enum
        # keys are fixed-case abbreviations (e.g. "Cu"/"Al", "SWA", "PVC") -
        # unlike the lowercase_with_underscores fields above, downcasing
        # these would actively break matching (e.g. "PVC" -> "pvc"), so
        # they're left as a plain, stripped passthrough instead.
        ColumnDefinition.new(key: :conductor_material, label: "Conductor Material", required: true,
          coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :insulation, label: "Insulation", coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :bedding, label: "Bedding", coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :armour, label: "Armour", coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :sheath, label: "Sheath", coercer: ->(value) { value.to_s.strip.presence }),
        # voltage_rating/temperature_rating's own keys mix case and
        # symbols (e.g. "600/1000V", "75˚C") - no safe generic
        # normalization exists for these, so left as a plain passthrough
        # too (an exact-match sheet value is required).
        ColumnDefinition.new(key: :voltage_rating, label: "Voltage Rating", coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :temperature_rating, label: "Temperature Rating", coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :groups, label: "Groups", required: true, coercer: ->(value) { value.to_s.strip.presence&.to_i }),
        ColumnDefinition.new(key: :csa, label: "CSA", required: true, coercer: ->(value) { value.to_s.strip.presence&.to_f }),
        ColumnDefinition.new(key: :bedding_od, label: "Bedding OD", coercer: ->(value) { value.to_s.strip.presence&.to_f }),
        ColumnDefinition.new(key: :overall_od, label: "Overall OD", coercer: ->(value) { value.to_s.strip.presence&.to_f }),
        # jsonb - the cell holds JSON text for an object or array, as an
        # export writes it, parsed (or rejected) by the model itself (see
        # JsonbTextInput).
        ColumnDefinition.new(key: :environment_protection, label: "Environment Protection",
          coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :applicable_standard, label: "Applicable Standard",
          coercer: ->(value) { value.to_s.strip.presence }),
        ColumnDefinition.new(key: :notes, label: "Notes")
      ]
    end

    def resolve_foreign_keys(row, context:)
      row.attributes[:discipline_id] = context[:discipline].id
    end

    # CableType's :detail is presence-validated but carries none of its
    # own columns in #permitted_attributes (see this class's own header
    # comment) - built blank here the same way
    # CableTypesController#after_build_hook does for the manual "new"
    # form, via Import::Base#build_record's own hook for this.
    def build_record(attributes)
      record = super
      detail_class = context[:discipline].cable_type_detail_class
      record.detail = detail_class.new if detail_class
      record
    end

    def authorize!(_rows, pundit_user:)
      discipline = context[:discipline]
      return if CableTypePolicy.new(pundit_user, discipline.cable_types.build).create?
      raise Pundit::NotAuthorizedError, "not allowed to import cable types into #{discipline.long_label}"
    end
  end
end
