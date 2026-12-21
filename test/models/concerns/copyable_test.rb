require 'test_helper'

class CopyableTest < ActiveSupport::TestCase
  test "excludes id and timestamps from a persisted source" do
    motor = create(:electrical_motor)

    attrs = Copyable.attributes_for_copy(motor)

    refute attrs.key?("id")
    refute attrs.key?("created_at")
    refute attrs.key?("updated_at")
  end

  test "carries over every other attribute as-is" do
    motor = create(:electrical_motor, notes: "copy me")

    attrs = Copyable.attributes_for_copy(motor)

    assert_equal "copy me", attrs["notes"]
    assert_equal motor.ingress_protection, attrs["ingress_protection"]
    assert_equal motor.frame_size, attrs["frame_size"]
  end

  test "excludes the given structural foreign key when one is passed" do
    location = create(:location)

    attrs = Copyable.attributes_for_copy(location, exclude_fk: "project_id")

    refute attrs.key?("project_id")
    assert_equal location.name, attrs["name"]
  end

  test "keeps the structural foreign key when none is given" do
    location = create(:location)

    attrs = Copyable.attributes_for_copy(location)

    assert attrs.key?("project_id")
  end
end
