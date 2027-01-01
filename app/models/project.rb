class Project < ApplicationRecord
  
  # === Mixins ===
  include PaperTrailHistory

  # === Constants ===
    enum :frequency, Constants.shared_enums.frequency.to_h, prefix: true
  VALID_CODE_REGEX = /[A-Z][A-Z]/

  # === Gem macros ===
  # Rolify can set roles scoped to project
  resourcify
  # Record all changes to this model's data
  has_paper_trail

  # === Attributes ===
  # The code is part of every document number and long_label below the
  # project, so it's fixed once the project is created.
  attr_readonly :code
  # Not persisted - the discipline codes chosen on the new-project form (see
  # ProjectsController#create). Read once, by create_disciplines, right
  # after this project is created.
  attr_accessor :discipline_codes

  # === Associations ===
  belongs_to :swatch, optional: true
  has_many :disciplines, dependent: :destroy
  has_many :tags, through: :disciplines
  has_many :documents, through: :disciplines
  has_many :doc_types, through: :disciplines
  has_many :cable_types, through: :disciplines
  has_many :change_management_requests,
              class_name: "ChangeManagement::Request",
              dependent: :destroy
  has_many :locations, dependent: :destroy
  has_many :workflows, dependent: :destroy
  has_many :change_management_proposals, class_name: "ChangeManagement::Proposal", dependent: :destroy
  has_many :change_management_orders, class_name: "ChangeManagement::Order", dependent: :destroy
  has_many :import_batches, class_name: "Import::Batch", dependent: :destroy

  # === Scopes ===
  scope :ordered, -> { order(:code) }

  # === Validations ===
  validates :code,        presence: true, length: { is: 2},
                          format: { with: VALID_CODE_REGEX },
                          uniqueness: true
  validates :title, presence: true, length: { maximum: 50 }

  # Presentation settings - see #long_label and Tag#label. label_separator
  # is one to three symbols or spaces (e.g. "-", ": ", " / "): import splits
  # a qualified tag reference on it, and discipline and project codes are
  # letters and digits only, so it can't contain either.
  validates :label_separator, length: { in: 1..3 }, format: { without: /[[:alnum:]]/ }
  validates :tag_prefix_separator, inclusion: { in: ["-", ""] }
  validates :tag_suffix_separator, inclusion: { in: [".", ""] }
  validates :tag_serial_digits, numericality: { only_integer: true, in: 1..6 }
  validate :tag_serial_digits_fit_existing_tags, on: :update

  # === Callbacks ===
  before_validation(on: :create) { self.code = code.upcase }
  after_create :create_disciplines

  # === Class methods ===
  def self.swatch
    Swatch.find_by(name: "app_theme")
  end

  # The values an attribute's validation allows, from its `in:` option -
  # see the presentation settings' validations.
  def self.allowed_values(attribute)
    validators_on(attribute).filter_map { |validator| validator.options[:in] }.first.to_a
  end
  
  # === Class methods - Queries ===
  # Provide SQL for ordering projects in the navigator
  def self.navigator_order_sql
    "projects.code ASC"
  end

  # === Public methods ===
  def label
    code
  end

  # The top of every long_label chain, so it has no parent to add.
  def long_label
    label
  end

  # Joins a parent's long_label to a child's label - every long_label below
  # the project is built with this.
  def chain_label(*parts)
    parts.join(label_separator)
  end

  # A tag's parts in this project's presentation - see Tag#label.
  def tag_label(prefix, serial, suffix)
    suffix_text = suffix.present? ? "#{tag_suffix_separator}#{suffix}" : ""
    "#{prefix}#{tag_prefix_separator}#{serial.to_s.rjust(tag_serial_digits, '0')}#{suffix_text}"
  end

  # === Private methods ===

  private

    def self.ransackable_attributes(auth_object = nil)
      ["code", "title", "description", "created_at", "updated_at", "frequency"]
    end

    def self.ransackable_associations(auth_object = nil)
      [ "disciplines", "tags", "cable_types" ]
    end

    # Only the disciplines explicitly chosen on the new-project form - see
    # Discipline.create_selected_for_project. A project with none selected
    # (e.g. created outside the form, from a test or the console) simply
    # starts with none; disciplines can always be added individually later.
    def create_disciplines
      Discipline.create_selected_for_project(self, codes: discipline_codes || [])
    end

    # Fewer digits than the project's largest serial would hide part of it.
    def tag_serial_digits_fit_existing_tags
      return unless will_save_change_to_tag_serial_digits? && tag_serial_digits.is_a?(Integer)
      largest = tags.maximum(:serial)
      return if largest.nil?
      needed = largest.to_s.length
      errors.add(:tag_serial_digits, :greater_than_or_equal_to, count: needed) if tag_serial_digits < needed
    end
end
