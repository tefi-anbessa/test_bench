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

  test_required_fields(:name)
  test_unique_fields(name: [:project])
  test_enum_field(:exposure, prefix: true)
  test_enum_field(:corrosivity, prefix: true)
  test_enum_translations(:exposure, :corrosivity)

  # Insert model specific tests here.
  # E.g. test electrical_demand for electrical models.

  test "name must not be too long" do
    @resource.name = "a" * 51
    refute @resource.valid?
    assert_includes @resource.errors[:name], I18n.t("errors.messages.too_long", count: 50)
  end

end