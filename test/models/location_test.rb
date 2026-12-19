require "test_helper"
require "helpers/nested_resource_model_tests"
require "helpers/model_test_macros"
class LocationTest < ActiveSupport::TestCase
  include NestedResourceModelTests
  include ModelTestMacros

  def setup
    setup_common_test_data
    setup_model_specific_data
  end

  def setup_model_specific_data
    @resource = create(:location, project: @project)
    # Insert model specific test setup here, including relationships with other models.
    # E.g. setup electrical_demand for electrical models.
  end

  # Override for the test_export_scope macro (see
  # test/helpers/model_test_macros.rb) - Location is :project-nested, so
  # setup_common_test_data gives it no @resource_discipline of its own.
  def export_discipline
    @project.disciplines.first
  end

  test_required_fields(:name)
  test_unique_fields(name: [:project])
  test_enum_field(:exposure, prefix: true)
  test_enum_field(:corrosivity, prefix: true)
  test_enum_translations(:exposure, :corrosivity)
  test_ransackable_search(:description)
  test_ransackable_association_search(:project, :title)

  # Insert model specific tests here.
  # E.g. test electrical_demand for electrical models.

  test "name must not be too long" do
    @resource.name = "a" * 51
    refute @resource.valid?
    assert_includes @resource.errors[:name], I18n.t("errors.messages.too_long", count: 50)
  end

  # Exportable (see app/models/concerns/exportable.rb). export_row has no
  # "tag" key (Location has no tag of its own), so it's tested by hand
  # below instead of via test_export_row.
  test_export_scope

  test "export_row returns a stable id and the location's exportable fields, including its parent" do
    child = create(:location, project: @project, parent: @resource)

    row = child.export_row

    assert_equal child.id, row["id"]
    assert_equal child.name, row["name"]
    assert_equal @resource.label, row["parent"]
    assert_equal child.exposure, row["exposure"]
    assert_equal child.exposure_notes, row["exposure_notes"]
    assert_equal child.corrosivity, row["corrosivity"]
    assert_equal child.corrosivity_notes, row["corrosivity_notes"]
    assert_equal child.description, row["description"]
  end

end