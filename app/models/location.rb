# frozen_string_literal: true
class Location < ApplicationRecord
  # === Mixins ===
    include Hierarchical
    include PaperTrailHistory
    include Exportable

  # === Constants ===
    # Fixed single nesting - see NestedResourcesController#nesting.
    NESTED_SCOPES = %i[project].freeze
    # Doubles as Import::Base's own permitted_attributes (see
    # app/services/import/locations.rb) and Copyable.attributes_for_copy's
    # whitelist - :project_id is included for import's sake (every row
    # needs it set by Import::Locations#resolve_foreign_keys to survive
    # the permitted_attributes slice), but single-copy always excludes it
    # anyway via NestedResourcesController#copy_from_source_resource's own
    # exclude_fk, the same way DocType's discipline_id does. :parent_id is
    # deliberately excluded - resolving a parent location by name on
    # import needs case-by-case judgement (ordering within the file,
    # ambiguous duplicate names, etc.), so an imported location is always
    # flat/root for now; parent assignment stays a manual follow-up edit.
    IMPORTABLE_ATTRIBUTES = %i[
      project_id name description exposure exposure_notes corrosivity corrosivity_notes
    ].freeze
    # enum declarations
    enum :exposure, Constants.location.exposure.to_h, prefix: true
    enum :corrosivity, Constants.location.corrosivity.to_h, prefix: true

  # === Gem macros ===
    has_paper_trail

  # === Attributes ===

  # === Associations ===
    belongs_to :project

  # === Scopes ===

  # === Validations ===
    validates :name, presence: true, length: { maximum: 50 }
    validates :name, uniqueness: { scope: :project_id }

  # === Callbacks ===

  # === Class methods ===
  def self.required_role
    :data_controller
  end

  def self.swatch
    Swatch.find_by(name: "app_theme")
  end

  # === Class methods - Queries ===
  # Provide SQL for ordering records in the navigator
  def self.navigator_order_sql
    "locations.name ASC"
  end

  # Overrides Exportable's default (which assumes a #discipline
  # association) - a Location belongs directly to a project, not any one
  # discipline, so every discipline in that project shares the same set
  # of locations. Only #discipline.project is actually used.
  def self.export_scope(discipline)
    where(project: discipline.project)
  end

  # === Public methods ===
  def label
    name
  end

  def long_label
    project.chain_label(project.long_label, label)
  end

  # Columns a spreadsheet export can be grouped by - see
  # Exportable.export_group_by_keys.
  def self.export_group_by_keys
    %w[parent]
  end

  # Exportable's row shape for this record (see
  # app/models/concerns/exportable.rb). Location has no tag of its own,
  # so there's no "tag" key here - #parent carries the hierarchy context
  # a flat location export still needs.
  def export_row
    {
      "id" => id,
      "name" => name,
      "parent" => parent&.label,
      "exposure" => exposure,
      "exposure_notes" => exposure_notes,
      "corrosivity" => corrosivity,
      "corrosivity_notes" => corrosivity_notes,
      "description" => description,
    }
  end

  protected

    # Location reaches its hierarchy scope directly - see
    # Hierarchical#hierarchy_scope.
    def hierarchy_scope
      project
    end

  # === Private methods ===
  private

    def self.ransackable_attributes(auth_object = nil)
      ["name", "description", "exposure", "exposure_notes", "corrosivity", "corrosivity_notes",
        "created_at", "updated_at"]
    end

    def self.ransackable_associations(auth_object = nil)
      ["project", "parent"]
    end
end