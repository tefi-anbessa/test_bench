require "test_helper"
require "helpers/nested_resource_model_tests"
require "helpers/model_test_macros"

class DocTypeTest < ActiveSupport::TestCase
  include NestedResourceModelTests
  include ModelTestMacros

  def setup
    setup_common_test_data # in nested_resource_model_tests.rb
    @resource = create(:doc_type, discipline: @discipline, code: "DOC")
  end

  test_required_fields(:code, :name, :storage_type)
  test_required_associations(:compliance_strategy)
  test_unique_fields(code: [:discipline])
  test_enum_field(:storage_type, prefix: true)
  test_enum_translations(:storage_type)

  # Insert model specific tests here.

  test "storage_type can be changed before any issue of this doc type exists" do
    @resource.storage_type = :file
    assert @resource.valid?
  end

  test "storage_type cannot be changed once any issue of this doc type has started progressing" do
    document = create(:document, doc_type: @resource)
    create(:issue, document: document)

    @resource.storage_type = :file
    refute @resource.valid?
    assert_includes @resource.errors[:storage_type],
      I18n.t("activerecord.errors.models.doc_type.attributes.storage_type.locked_after_start")
  end

  test "generate_snapshot_content returns the discipline's load list" do
    document = create(:document, doc_type: @resource)
    demand = create(:electrical_demand,
      demandable: create(:electrical_light_cct, discipline: @discipline))

    content = @resource.generate_snapshot_content(document)

    assert_equal 1, content.size
    row = content.first
    assert_equal demand.id, row["id"]
    assert_equal demand.full_tag, row["tag"]
  end

  test "generate_snapshot_content excludes load list entries from other disciplines" do
    document = create(:document, doc_type: @resource)
    create(:electrical_demand, demandable: create(:electrical_light_cct))

    assert_equal [], @resource.generate_snapshot_content(document)
  end

  test "code must not be too long" do
    @resource.code = "a" * 7
    refute @resource.valid?
    assert_includes @resource.errors[:code], I18n.t("errors.messages.too_long", count: 6)
  end

  test "name must not be too long" do
    @resource.name = "a" * 51
    refute @resource.valid?
    assert_includes @resource.errors[:name], I18n.t("errors.messages.too_long", count: 50)
  end

  test "label returns code" do
    assert_equal @resource.code, @resource.label
  end

  test "long_label returns discipline.code and code" do
    expected = "#{@discipline.code}: DOC"
    assert_equal expected, @resource.long_label
  end
end
