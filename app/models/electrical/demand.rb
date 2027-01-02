# frozen_string_literal: true
module Electrical
  class Demand < Base
    # === Mixins ===
    include PaperTrailHistory
    include Exportable

    # === Constants ===
    enum :frequency, Constants.shared_enums.frequency.to_h, prefix: true
    # Enums
    enum :basis, Constants.electrical.load_basis.to_h
    enum :config, Constants.electrical.load_configuration.to_h

    # === Gem macros ===
    has_paper_trail

    # === Attributes ===
    attr_accessor :other_supply
    attribute :power_factor, default: 1.0
    attribute :duty, default: 1.0

    # === Associations ===
    # Demandable types are the models that can have electrical load information attached.
    delegated_type :demandable, types: Constants.electrical.loadable, required: true

    has_one :incomer, as: :to, class_name: 'Cable', dependent: :nullify
    has_one :feeder, as: :from, class_name: 'Cable', dependent: :nullify
    # Find the circuit that supplies power to this demand
    has_one :circuit, through: :incomer, source: :from, source_type: "Electrical::Circuit"

    # === Scopes ===
    scope :with_tags, -> {
      joins(<<~SQL)
        INNER JOIN tags
          ON tags.tagable_type = electrical_demands.demandable_type
        AND tags.tagable_id = electrical_demands.demandable_id
      SQL
    }

    # === Validations ===
    # Validations
    validates :config, presence: true
    validates :basis, presence: true
    validate :demandable_must_have_tag, if: :demandable?
    
    validates :supply, numericality: { greater_than: 0.0 }, allow_nil: true
    
    validates :power_factor, 
      numericality: { in: -1.0..1.0 }, 
      allow_nil: true,
      exclusion: { in: [0.0], message: I18n.t("activerecord.errors.attributes.electrical/demand.power_factor.zero_pf") }
      
    validates :duty, numericality: { in: 0.0..1.0 }, allow_nil: true

    # === Callbacks ===
    before_validation :set_supply
    before_save :apply_load_calculation

    # === Class methods ===
    # required_role is inherited from Electrical::Base (:designer).

    # === Class methods - Queries ===
    # Provide SQL for ordering records in the navigator
    def self.navigator_order_sql
      <<~SQL.squish
        projects.code ASC,
        disciplines.sort_order ASC,
        tags.full_tag ASC
      SQL
    end

    # Overrides Exportable's default (which assumes a direct or
    # through: :tag discipline association) - a Demand only reaches its
    # tag/discipline through its demandable, so it needs the same join
    # #with_tags already uses elsewhere.
    def self.export_scope(discipline)
      with_tags.where(tags: { discipline_id: discipline.id }).order("electrical_demands.id")
    end

    # === Public methods ===

    # Columns a spreadsheet export can be grouped by - see
    # Exportable.export_group_by_keys.
    def self.export_group_by_keys
      %w[basis config]
    end

    # Basis labels are longer than a sheet name allows - see
    # Exportable.export_sheet_name_raw_keys.
    def self.export_sheet_name_raw_keys
      %w[basis]
    end

    # Exportable's row shape for this record (see
    # .claude/plans/export-engine.md) - this load list's one real
    # consumer so far is DataSnapshot.export_content.
    def export_row
      {
        "id" => id,
        "tag" => label,
        "service" => service,
        "basis" => basis,
        "config" => config,
        "supply" => supply&.to_f,
        "current" => current&.to_f,
        "power" => power&.to_f,
        "power_factor" => power_factor&.to_f,
        "vector" => vector&.to_f,
        "duty" => duty&.to_f,
      }
    end

    def tag
      # Deliberately always a fresh query, not demandable&.tag - a cached
      # association can go stale relative to the DB (e.g. after some other
      # code path updates the tag's row), whereas this always reflects the
      # current row. Don't "optimize" this into reusing an association cache.
      @tag ||= Tag.find_by(
        tagable_type: demandable_type,
        tagable_id: demandable_id
      )
    end
    delegate :service, :stage, :location, :label, :long_label, :full_tag, to: :tag

    def conductor_count
      case self.config
      when "dc", "one"
        1
      when "two_120", "two_180"
        2
      when "three_3c", "three_4c"
        3
      else
        1
      end
    end

    # === Private methods ===
    private

    # Recalculates whichever of current/power/power_factor/vector are derived
    # (rather than user-entered) for the current basis, via LoadCalculator -
    # see app/services/electrical/load_calculator.rb. Keeps persisted values
    # consistent with what the form's live JS calculation shows.
    def apply_load_calculation
      calculator = Electrical::LoadCalculator.new(
        basis: basis, config: config, supply: supply,
        current: current, power: power, power_factor: power_factor, vector: vector
      )
      self.current = calculator.current
      self.power = calculator.power
      self.power_factor = calculator.power_factor
      self.vector = calculator.vector
    end

    def set_supply
      self.supply = other_supply if other_supply.present?
    end

    def demandable?
      demandable.present?
    end

    def demandable_must_have_tag
      return unless demandable?
      return if demandable.respond_to?(:tag) && demandable.tag.present?
      
      errors.add(:base, message: I18n.t("activerecord.errors.attributes.electrical/demand.demandable.tag_association",
                                        model: demandable_type.constantize.model_name.human))
    end

    def self.ransackable_attributes(auth_object = nil)
      ["circuit", "basis", "basis_notes", "supply", "config", "power", "vector",
      "power_factor", "current", "duty", "created_at", "updated_at",
      "tag_full_tag", "demandable_type", "frequency"]
    end

    def self.ransackable_associations(auth_object = nil)
      ["demandable", "tag", "discipline", "project", "incomer", "feeder", "circuit"]
    end
  end
end