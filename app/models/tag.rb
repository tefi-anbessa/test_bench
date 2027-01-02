class Tag < ApplicationRecord
  # === Mixins ===
  include Hierarchical
  include PaperTrailHistory
  include Exportable

  # === Constants ===
  # Index can be reached scoped to either parent - discipline is this
  # record's own true, direct parent (see belongs_to below); project is a
  # broader, index-only convenience. Order matters - see
  # CableType::NESTED_SCOPES.
  NESTED_SCOPES = %i[discipline project].freeze

  # The single allowlist for what a user (via the manual form) or a
  # spreadsheet import may set directly - see TagsController#tag_params and
  # Import::Tags#permitted_attributes.
  IMPORTABLE_ATTRIBUTES = %i[discipline_id stage prefix serial suffix service notes tagable_type parent_id location_id].freeze

  # The serial's width in the full_tag and loop_id generated columns. Users
  # see the project's own tag_serial_digits instead - see #label.
  FULL_TAG_DIGITS = 6

  # A tag as it's typed or displayed: prefix letters, an optional separator,
  # digits, then an optional separator and suffix letters.
  TAG_PARTS_PATTERN = /\A([A-Za-z]+)[^[:alnum:]]?(\d+)(?:[^[:alnum:]]?([A-Za-z]+))?\z/

  # === Gem macros ===
  has_paper_trail

  # === Attributes ===

  # Lock discipline after creation. A tag's discipline drives which tagable types are valid,
  # so moving a tag to a different discipline after the fact is not a supported operation.
  attr_readonly :discipline_id

  # === Associations ===
  delegated_type :tagable, types: Constants.tagable, optional: true, dependent: :destroy
  belongs_to :discipline
  has_one :project, through: :discipline
  belongs_to :location, optional: true

  has_many :loop_elements,
           ->(tag) { where(discipline_id: tag.discipline_id) },
           class_name: "Tag",
           primary_key: :loop_id,
           foreign_key: :loop_id

  # === Scopes ===
  # Sort by loop_id, then by full_tag
  # scope :sort_by_loop, -> { order(:loop_id, :prefix, :suffix) }
  # Sort by prefix/serial/suffix
  # scope :sort_by_tag, -> { order(:prefix, :serial, :suffix) }
  # 

  # === Validations ===
  validates :prefix, presence: true
  validates :prefix, format: { with: /\A[a-zA-Z]+\z/, message: :only_letters }
  validates :prefix, length: { in: 1..6 }

  validates :serial, presence: true
  validates :serial, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :serial_fits_project_digits
  validates :suffix, length: { maximum: 5 }
  validates :service, length: { maximum: 40 }
  validates :stage, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 10 }

  # Prevent changing tagable association if it's already set and valid
  # Allow reset if existing is not valid.
  validate :validate_tagable_reassignment, on: :update

  # Allow setting tagable_type without tagable_id to indicate intended type
  validates :tagable_type, inclusion: { in: Constants.tagable }, allow_nil: true

  # Ensure the tagable type actually belongs to this tag's discipline (see
  # Discipline#accepts_tagable_type?) - e.g. an Electrical::Heater can't be
  # set on a tag whose discipline is Instrument.
  validate :validate_tagable_matches_discipline_module, if: -> { discipline.present? && tagable_type.present? }

  # Ensure a tagable is only associated with one tag
  validate :tagable_not_already_associated, if: -> { tagable_id.present? && tagable_type.present? }
  
  # Ensure tag is unique within the same discipline
  # This is required because of doubts over using a database uniqueness contraint with 
  # suffix, which may be null.
  validate :validate_tag_uniqueness

  # === Callbacks ===
  before_validation :clear_tagable_id_if_invalid, on: :update
  nilifies_blank :tagable_type

  # === Class methods ===

  # Tag is cross-module (not namespaced under any one discipline's Base),
  # so it defines this directly rather than inheriting it.
  def self.required_role
    :designer
  end

  def self.safe_tagable_types
    Tag.tagable_types.select{ |type| type.safe_constantize.present? }
  end

  # === Class methods - Queries ===
  # Provide SQL for ordering tags in the navigator
  # Tag model is a special case, tags are ordered differently if the discipline uses ISA51 prefix schema
  def self.navigator_order_sql
    <<~SQL.squish
      projects.code ASC,
      disciplines.sort_order ASC,
      CASE
        WHEN COALESCE(
          disciplines.prefix_schema->>'type',
          disciplines.prefix_schema->>'name'
        ) = 'isa51'
        THEN tags.loop_id
        ELSE tags.full_tag
      END ASC,
      tags.full_tag ASC
    SQL
  end

  # LEGACY CODE?
  # Returns tags grouped by their loop identifier
  # @return [Hash] Tags grouped by loop_id
  def self.grouped_by_loop
    all.group_by(&:loop_id)
  end

  # The stored full_tag for the given parts.
  def self.compose_full_tag(prefix, serial, suffix)
    "#{prefix}#{serial.to_s.rjust(FULL_TAG_DIGITS, '0')}#{suffix}"
  end

  # Splits a tag typed in any project's presentation ("PT-0001.A",
  # "PT0001A", "PT000001A") into its parts. Returns nil if the text isn't a
  # whole tag.
  def self.parse_parts(text)
    match = text.to_s.strip.match(TAG_PARTS_PATTERN)
    return nil unless match
    prefix, serial, suffix = match[1].upcase, match[2].to_i, match[3]
    { prefix: prefix, serial: serial, suffix: suffix, full_tag: compose_full_tag(prefix, serial, suffix) }
  end

  # Parses a tag reference as it's typed, exported or shown in the UI:
  # bare ("PT-0001"), qualified by discipline ("E-PT-0001"), or the full
  # long_label ("PRJ-E-PT-0001"). The qualifiers are split on the project's
  # label_separator and only accepted when they name this project and one of
  # its disciplines, so a prefix separator that matches label_separator
  # isn't mistaken for one. Spaces around the separator's symbols are
  # optional, so "PRJ:E:PT-0001" matches a ": " separator; a separator of
  # spaces only matches any run of spaces. Returns the parts from
  # .parse_parts plus :discipline_code (nil for a bare tag), or nil if it
  # isn't a tag.
  def self.parse_reference(value, project)
    text = value.to_s.strip
    sep = label_separator_pattern(project.label_separator)
    codes = project.disciplines.pluck(:code)

    head, rest = text.split(sep, 2)
    if rest && head.casecmp?(project.code)
      code, tail = rest.split(sep, 2)
      parts = parse_parts(tail) if tail && codes.include?(code.upcase)
      return parts.merge(discipline_code: code.upcase) if parts
    end
    if rest && codes.include?(head.upcase)
      parts = parse_parts(rest)
      return parts.merge(discipline_code: head.upcase) if parts
    end
    parse_parts(text)&.merge(discipline_code: nil)
  end

  def self.label_separator_pattern(separator)
    symbols = separator.to_s.strip
    symbols.empty? ? /\s+/ : /\s*#{Regexp.escape(symbols)}\s*/
  end
  private_class_method :label_separator_pattern

  # ILIKE patterns for a search term typed in a project's tag presentation.
  # The term as typed, without the separators, matches a partial tag; a
  # whole tag is also matched in its stored, fully padded form.
  def self.full_tag_search_patterns(term)
    stripped = term.to_s.strip.gsub(/[^[:alnum:]]/, "")
    patterns = ["%#{sanitize_sql_like(stripped)}%"]
    parts = parse_parts(term)
    patterns << "%#{sanitize_sql_like(parts[:full_tag])}%" if parts
    patterns.uniq
  end

  # === Public methods ===

  # The tag in its project's presentation - see Project#tag_prefix_separator,
  # #tag_suffix_separator and #tag_serial_digits.
  def label
    return nil if serial.nil? || discipline.nil?
    discipline.project.tag_label(prefix, serial, suffix)
  end

  def long_label
    discipline.project.chain_label(discipline.long_label, label)
  end

  # Columns a spreadsheet export can be grouped by - see
  # Exportable.export_group_by_keys.
  def self.export_group_by_keys
    %w[discipline tagable_type location stage parent]
  end

  # Exportable's row shape for this record (see
  # app/models/concerns/exportable.rb) - Import::Tags' columns, so an
  # exported sheet imports back. tagable_type is the class name, which
  # that import matches; parent is qualified by its discipline code, a
  # form Tag.parse_reference reads.
  def export_row
    {
      "id" => id,
      "full_tag" => label,
      "discipline" => discipline.label,
      "tagable_type" => tagable_type,
      "service" => service,
      "location" => location&.label,
      "stage" => stage,
      "parent" => parent && discipline.project.chain_label(parent.discipline.label, parent.label),
      "notes" => notes,
    }
  end

  # loop_id in the project's presentation.
  def loop_label
    "#{prefix.to_s.first&.upcase}#{serial.to_s.rjust(discipline.project.tag_serial_digits, '0')}"
  end

  # Only use for tests
  def next_serial
    Tag.where(discipline: discipline, prefix: prefix, suffix: suffix)
      .maximum(:serial)
      .to_i + 1
  end

  # Public method to parse prefix components for form display
  def prefix_parts
    return nil unless prefix.present? && discipline&.prefix_schema.present?
    parts = {}
    chars = prefix.chars
    if discipline.custom_schema?
      parser = discipline.prefix_schema['type'].to_sym
      schema = discipline.prefix_schema.with_indifferent_access
    else
      parser = Constants.prefix_schemata[discipline.prefix_schema['name'].to_sym][:type].to_sym
      schema = Constants.prefix_schemata[discipline.prefix_schema['name'].to_sym].with_indifferent_access
    end

    case parser
    when :isa51
      char = chars.shift()
      # Check measured variables if they exist
      if schema[:measured_variable]&.keys&.map(&:to_s)&.include?(char)
        parts[:measured_variable] = char
      else
        # No valid measured variable character, not a valid isa prefix...
        return nil
      end

      char = chars.shift()
      # Check modifiers if they exist (optional section)
      if schema[:modifier]&.keys&.map(&:to_s)&.include?(char)
        parts[:modifier] = char
        if char >= "S"
          # Check output functions before committing - S, X, Y, Z can be either modifier or function.
          # If char is also a valid function, check that the following character is a valid function.
          # If not, the modifier is not a modifier, it is the function. Got it?
          if schema[:readout_function]&.keys&.map(&:to_s)&.include?(parts[:modifier]) ||
            schema[:output_function]&.keys&.map(&:to_s)&.include?(parts[:modifier])
            char = chars.shift()
            if schema[:readout_function]&.keys&.map(&:to_s)&.include?(char) ||
              schema[:output_function]&.keys&.map(&:to_s)&.include?(char)
              # It's ok, we have a valid function, leave modifier as it is.
              chars.unshift(char)
            else
              # It's a problem, modifier is probably the function.
              chars.unshift(char)
              chars.unshift(parts[:modifier])
              parts[:modifier] = nil
            end
          end
        end
      else
        chars.unshift(char)
        parts[:modifier] = nil
      end
      char = chars.shift()
      # Check functions - either readout or output functions
      if schema[:readout_function]&.keys&.map(&:to_s)&.include?(char)
        parts[:readout_function] = char
        parts[:output_function] = nil
      elsif schema[:output_function]&.keys&.map(&:to_s)&.include?(char)
        parts[:readout_function] = nil
        parts[:output_function] = char
      else
        # No function character, not a valid isa prefix...
        return nil
      end

      # Check modifier functions if they exist (optional section)
      mf = chars.join # remaining characters
      if schema[:modifier_function]&.keys&.map(&:to_s)&.include?(mf)
        parts[:modifier_function] = mf
      else
        parts[:modifier_function] = nil
      end
      return parts

    when :dim2
      parts[:part1] = schema[:part1].keys.map(&:to_s).find { |p| prefix.start_with?(p) }
      return nil unless parts[:part1] # not a valid dim2 prefix
      parts[:part2] = prefix[parts[:part1].length..-1]
      unless parts[:part2].present? && schema[:part2]&.key?(parts[:part2].to_sym)
        parts[:part2] = nil # return valid part 1 and nil part 2
      end
      return parts

    when :dim1
      if schema[:prefix]&.keys&.map(&:to_s)&.include?(chars.join)
        parts[:prefix] = chars.join
      else
        # Not a valid prefix in the standard list.
        return nil
      end 
      return parts

    when :default
      parts[:prefix] = prefix
      return parts
    end
  end

  protected

    # Tag reaches its hierarchy scope indirectly, through its discipline -
    # see Hierarchical#hierarchy_scope.
    def hierarchy_scope
      discipline.project
    end

  # === Private methods ===

  private

    def normalize_tagable_type
      self.tagable_type = self.tagable_type&.to_s&.classify
    end

    def clear_tagable_id_if_invalid
      # Do nothing if previous association was valid.
      type_was = tagable_type_in_database
      klass = type_was.present? ? type_was.safe_constantize : nil
      return if klass && klass.find_by(id: tagable_id_in_database).present?
      if will_save_change_to_tagable_type?
        self.tagable_id = nil
      end
    end
  
    # Custom validation to handle suffix uniqueness with NULL values in the database
    def validate_tag_uniqueness
      return unless discipline_id && prefix && serial
      
      # Convert empty string to nil for comparison
      suffix_value = suffix.presence
      
      # Check for existing tags with the same combination within the same discipline
      existing = self.class.where(
        discipline_id: discipline_id,
        prefix: prefix,
        serial: serial
      ).where("COALESCE(suffix, '') = ?", suffix_value.to_s)
      
      # Exclude self from the check if this is an update
      existing = existing.where.not(id: id) if persisted?
      
      errors.add(:base, I18n.t("errors.messages.taken")) if existing.any?
    end
    
    def serial_fits_project_digits
      return unless serial.is_a?(Integer) && discipline&.project
      limit = 10**discipline.project.tag_serial_digits
      errors.add(:serial, :less_than, count: limit) unless serial < limit
    end

    def validate_tagable_matches_discipline_module
      return if discipline.accepts_tagable_type?(tagable_type)
      errors.add(:tagable_type, I18n.t("activerecord.errors.models.tag.attributes.tagable_type.discipline_mismatch"))
    end

    # Prevent re-assigning a tagable to a different tag
    def tagable_not_already_associated
      return unless tagable_id.present? && tagable_type.present?
      
      existing_tag = Tag.where(
        tagable_id: tagable_id,
        tagable_type: tagable_type
      ).where.not(id: id).exists?
      
      if existing_tag
        errors.add(:tagable, I18n.t("activerecord.errors.custom.already_associated", 
          child: tagable_type.constantize.model_name.human,
          parent: self.class.model_name.human))
      end
    end

    # Prevent changing tagable association if it's already set and valid
    def validate_tagable_reassignment
      return unless will_save_change_to_tagable_type? || will_save_change_to_tagable_id?
      type_was = tagable_type_in_database
      id_was = tagable_id_in_database
      return if id_was.nil? || type_was.nil?
      
      # Allow changes if the current association is invalid
      return unless self.class.tagable_types.include?(type_was)
      return if type_was.constantize.where(id: id_was).none?
      
      errors.add(:base, I18n::t("activerecord.errors.models.tag.attributes.tagable_type.change_tagable")) 
    end

    def self.ransackable_attributes(auth_object = nil)
      ["discipline_id", "prefix", "serial", "suffix", "full_tag", "loop_id", "service", "stage",
        "notes", "parent_id", "created_at", "updated_at"]
    end

    def self.ransackable_associations(auth_object = nil)
      ["discipline", "project", "parent", "children", "location"] + Tag.tagable_types.map { |type| type.underscore.pluralize }
    end
end
