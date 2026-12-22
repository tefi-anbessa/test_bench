# app/services/import/doc_types.rb
module Import
  # DocType plugin for the import framework - see Import::Base for what's
  # generic. Resolved by Import::Base.registered("doc_types") via naming
  # convention. Only ever reachable discipline-nested (see
  # .claude/plans/backload-copy-import.md's Part 2) - context[:discipline]
  # is always present, so unlike Import::Tags there's no project-wide,
  # per-row discipline column/resolution to support.
  class DocTypes < Base
    def model_class
      DocType
    end

    def permitted_attributes
      DocType::IMPORTABLE_ATTRIBUTES
    end

    def column_definitions
      [
        ColumnDefinition.new(key: :code, label: "Code", required: true),
        ColumnDefinition.new(key: :name, label: "Name", required: true),
        ColumnDefinition.new(key: :description, label: "Description"),
        # storage_type is an enum with lowercase_with_underscores keys (see
        # DocType) - normalizing case/spacing here means "File" or "file "
        # from a real spreadsheet still matches, rather than failing record
        # validation with a raw ArgumentError (same reasoning as
        # Import::Electrical::Motors#own_column_definitions).
        ColumnDefinition.new(key: :storage_type, label: "Storage Type", required: true,
          coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
        ColumnDefinition.new(key: :compliance_strategy, label: "Compliance Strategy", required: true)
      ]
    end

    def resolve_foreign_keys(row, context:)
      row.attributes[:discipline_id] = context[:discipline].id
      resolve_compliance_strategy!(row)
    end

    def authorize!(_rows, pundit_user:)
      discipline = context[:discipline]
      return if DocTypePolicy.new(pundit_user, discipline.doc_types.build).create?
      raise Pundit::NotAuthorizedError, "not allowed to import doc types into #{discipline.long_label}"
    end

    private

    # ComplianceStrategy is a global, project-unscoped resource (see its own
    # header comment) - resolved by its own unique :code, not scoped to the
    # destination discipline/project the way a catalog reference would be.
    def resolve_compliance_strategy!(row)
      value = row.attributes.delete(:compliance_strategy)
      if value.blank?
        row.add_resolution_error("No compliance strategy could be determined for this row - map a Compliance Strategy column")
        return
      end

      strategy = ComplianceStrategy.find_by(code: value.to_s.strip)
      if strategy
        row.attributes[:compliance_strategy_id] = strategy.id
      else
        row.add_resolution_error("Compliance strategy '#{value}' not found")
      end
    end
  end
end
