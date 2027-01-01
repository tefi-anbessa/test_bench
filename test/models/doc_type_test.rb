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
  test_ransackable_search(:name)
  test_ransackable_association_search(:discipline, :notes)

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

  test "code must not be too long" do
    doc_type = build(:doc_type, discipline: @discipline, code: "a" * 7)
    refute doc_type.valid?
    assert_includes doc_type.errors[:code], I18n.t("errors.messages.too_long", count: 6)
  end

  test "code is read-only once created" do
    assert_raises(ActiveRecord::ReadonlyAttributeError) { @resource.code = "OTHER" }
  end

  test "name must not be too long" do
    @resource.name = "a" * 51
    refute @resource.valid?
    assert_includes @resource.errors[:name], I18n.t("errors.messages.too_long", count: 50)
  end

  test "label returns code" do
    assert_equal @resource.code, @resource.label
  end

  test "long_label chains project, discipline and code" do
    expected = "#{@discipline.project.code}-#{@discipline.code}-DOC"
    assert_equal expected, @resource.long_label
  end
end
