# app/services/import/locations.rb
module Import
  # Location plugin for the import framework - see Import::Base for what's
  # generic. Resolved by Import::Base.registered("locations") via naming
  # convention. Project-wide only - Location has no discipline association
  # at all (see app/models/location.rb's own comment), unlike every other
  # importer, which always resolves a discipline.
  class Locations < Base
    def model_class
      Location
    end

    def permitted_attributes
      Location::IMPORTABLE_ATTRIBUTES
    end

    def column_definitions
      [
        ColumnDefinition.new(key: :name, label: "Name", required: true),
        ColumnDefinition.new(key: :description, label: "Description"),
        ColumnDefinition.new(key: :exposure, label: "Exposure",
          coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
        ColumnDefinition.new(key: :exposure_notes, label: "Exposure Notes"),
        ColumnDefinition.new(key: :corrosivity, label: "Corrosivity",
          coercer: ->(value) { value.to_s.strip.downcase.tr(" ", "_").presence }),
        ColumnDefinition.new(key: :corrosivity_notes, label: "Corrosivity Notes")
      ]
    end

    # No discipline column to map at all - every row belongs to
    # context[:project] unconditionally.
    def resolve_foreign_keys(row, context:)
      row.attributes[:project_id] = context[:project].id
    end

    def authorize!(rows, pundit_user:)
      return if LocationPolicy.new(pundit_user, context[:project].locations.build).import?
      raise Pundit::NotAuthorizedError, "not allowed to import locations into #{context[:project].label}"
    end
  end
end
