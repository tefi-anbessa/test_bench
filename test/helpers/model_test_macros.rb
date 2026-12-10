# frozen_string_literal: true
# Class-level macros for model tests: enum keys, required and unique fields.
# Used by tagable and scaffold model tests. The model's own enum keys must match
# the Constants entry it reads, and every key needs a translation in every locale.
module ModelTestMacros
  extend ActiveSupport::Concern

  # Overridable hooks for the test_export_scope/test_export_row macros
  # below - default to the tagable convention (TagableModelTests'
  # setup_common_test_data sets exactly these ivars), so a tagable model
  # test needs no override at all. A model with its own setup (e.g.
  # DemandTest's @demand/@discipline) overrides #export_resource and
  # #export_discipline only; #export_second_resource stays nil when
  # there's no equivalent of @resource2 to assert inclusion of too.
  def export_resource
    @resource
  end

  def export_second_resource
    @resource2
  end

  def export_discipline
    @resource_discipline
  end

  class_methods do
    # Exportable (see app/models/concerns/exportable.rb). Generic across
    # every Exportable model, tagable or not - #export_resource/
    # #export_discipline (and optionally #export_second_resource) are the
    # only per-model hooks it needs.
    def test_export_scope
      define_method("test_export_scope_filters_by_discipline") do
        model = export_resource.class
        other = create(model.model_name.singular)

        scope = model.export_scope(export_discipline)

        assert_includes scope, export_resource
        assert_includes scope, export_second_resource if export_second_resource
        refute_includes scope, other
      end
    end

    # Exportable's row shape (see app/models/concerns/exportable.rb) -
    # covers the plain column/attribute pass-throughs every export_row
    # starts with ("id"/"tag" plus the given fields, each read straight
    # off the record via public_send). A field computed from an
    # association or something other than a bare attribute (e.g.
    # Cable#export_row's "cable_type"/"from"/"to", Switchboard's
    # "circuit_count") doesn't fit this and needs its own hand-written
    # assertion alongside this macro instead.
    def test_export_row(*fields)
      define_method("test_export_row_returns_exportable_fields") do
        row = export_resource.export_row

        assert_equal export_resource.id, row["id"]
        assert_equal export_resource.full_tag, row["tag"]
        fields.each do |field|
          assert_equal export_resource.public_send(field), row[field.to_s]
        end
      end
    end
    # constants_path overrides the default per-model path for enums shared
    # between models (e.g. cable.voltage_rating, enums.pressure_unit).
    def test_enum_field(field, prefix: false, constants_path: nil)
      define_method("test_#{field}_enum_matches_constants") do
        path = constants_path ? constants_path.split(".") : [*@resource.class.name.underscore.split("/"), field]
        expected_keys = path.reduce(Constants) { |node, name| node.public_send(name) }.to_h.keys.map(&:to_s)
        actual_keys = @resource.class.public_send(field.to_s.pluralize).keys
        assert_equal expected_keys.sort, actual_keys.sort,
          "Expected enum #{field} keys to match Constants.#{path.join('.')}"
        actual_keys.each do |key|
          method = prefix ? "#{field}_#{key}?" : "#{key}?"
          assert_respond_to @resource, method,
            "Expected enum #{field} to respond to #{method}"
        end
      end
    end

    # Every enum key needs a label in every locale, otherwise views show a
    # "translation missing" string. See ApplicationRecord.human_enum_name.
    def test_enum_translations(*fields)
      define_method("test_enum_translations_present") do
        fields.each do |field|
          @resource.class.public_send(field.to_s.pluralize).keys.each do |key|
            I18n.available_locales.each do |locale|
              translation_key = @resource.class.enum_translation_key(field, key)
              assert I18n.exists?(translation_key, locale),
                "Missing #{locale} translation for #{translation_key}"
            end
          end
        end
      end
    end

    def test_required_fields(*fields)
      define_method("test_required_fields_presence") do
        fields.each do |field|
          model = @resource.dup
          model.public_send("#{field}=", nil)

          refute model.valid?, "Expected #{field} to be invalid when nil"
          assert_includes model.errors[field], I18n.t("errors.messages.blank"),
            "Expected #{field} to have a blank error, got #{model.errors[field].inspect}"
        end
      end
    end

    # belongs_to reports "must exist" (:required) rather than "blank".
    def test_required_associations(*fields)
      define_method("test_required_associations_presence") do
        fields.each do |field|
          model = @resource.dup
          model.public_send("#{field}=", nil)

          refute model.valid?, "Expected #{field} to be invalid when nil"
          assert_includes model.errors[field], I18n.t("errors.messages.required"),
            "Expected #{field} to have a required error, got #{model.errors[field].inspect}"
        end
      end
    end

    # Plain fields are unscoped uniqueness (the whole-table duplicate check
    # below is sufficient on its own). A field: [:scope, ...] keyword pair
    # is scoped uniqueness - a factory-built duplicate normally gets its
    # own independent scope association (e.g. a different project), which
    # would make it legitimately valid, so the listed scope association(s)
    # are also copied from @resource onto the duplicate first.
    def test_unique_fields(*fields, **scoped_fields)
      define_method("test_unique_fields_uniqueness") do
        fields.index_with { [] }.merge(scoped_fields).each do |field, scope_fields|
          duplicate = build(@resource.class.model_name.singular)
          duplicate.public_send("#{field}=", @resource.public_send(field))
          scope_fields.each { |scope| duplicate.public_send("#{scope}=", @resource.public_send(scope)) }

          refute duplicate.valid?, "Expected #{field} to be invalid when duplicated"
          assert_includes duplicate.errors[field], I18n.t("errors.messages.taken"),
            "Expected #{field} to have a taken error, got #{duplicate.errors[field].inspect}"
        end
      end
    end
  end
end
