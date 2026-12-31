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

  test "polymorphic_columns_for lists the id and type columns of every polymorphic belongs_to" do
    assert_equal %w[from_id from_type to_id to_type], Copyable.polymorphic_columns_for(Cable).sort
  end

  test "never copies polymorphic columns for a model without IMPORTABLE_ATTRIBUTES" do
    role = Role.new(name: "project_manager", resource_type: "Project", resource_id: 1)

    attrs = Copyable.attributes_for_copy(role)

    refute attrs.key?("resource_type")
    refute attrs.key?("resource_id")
    assert_equal "project_manager", attrs["name"]
  end

  test "catalog_references_for detects a belongs_to whose target is its own discipline-scoped catalog" do
    refs = Copyable.catalog_references_for(Cable)

    assert_includes refs.map(&:name), :cable_type
  end

  test "catalog_references_for excludes polymorphic associations" do
    refs = Copyable.catalog_references_for(Cable)

    refute_includes refs.map(&:name), :from
    refute_includes refs.map(&:name), :to
  end

  test "find_catalog_match finds an equivalent catalog row in the destination discipline" do
    source_discipline = create(:project).disciplines.find_by(code: "E")
    destination_discipline = create(:project).disciplines.find_by(code: "E")
    source_type = create(:electrical_cable_type, discipline: source_discipline, notes: "shared spec")
    destination_type = create(:electrical_cable_type, discipline: destination_discipline, notes: "shared spec")

    match = Copyable.find_catalog_match(source_type, destination_discipline)

    assert_equal destination_type, match
  end

  test "find_catalog_match returns nil when no equivalent exists yet" do
    source_discipline = create(:project).disciplines.find_by(code: "E")
    destination_discipline = create(:project).disciplines.find_by(code: "E")
    source_type = create(:electrical_cable_type, discipline: source_discipline)

    assert_nil Copyable.find_catalog_match(source_type, destination_discipline)
  end

  test "find_catalog_match ignores CableType's own generated code and spec_summary" do
    source_discipline = create(:project).disciplines.find_by(code: "E")
    destination_discipline = create(:project).disciplines.find_by(code: "E")
    source_type = create(:electrical_cable_type, discipline: source_discipline, notes: "shared spec")
    destination_type = create(:electrical_cable_type, discipline: destination_discipline, notes: "shared spec")
    # Both disciplines' first cable type generates the same "PD-001" code
    # independently (see CableType#generate_code) - force a mismatch here
    # so the test actually proves :code is excluded, not just coincidence.
    destination_type.update_column(:code, "PD-999")

    refute_equal source_type.code, destination_type.code
    assert_equal destination_type, Copyable.find_catalog_match(source_type, destination_discipline)
  end

  test "resolve_catalog_references maps the foreign key to the matched id" do
    source_discipline = create(:project).disciplines.find_by(code: "E")
    destination_discipline = create(:project).disciplines.find_by(code: "E")
    source_type = create(:electrical_cable_type, discipline: source_discipline, notes: "shared spec")
    destination_type = create(:electrical_cable_type, discipline: destination_discipline, notes: "shared spec")
    cable = create(:cable, cable_type: source_type)

    resolved = Copyable.resolve_catalog_references(cable, destination_discipline)

    assert_equal destination_type.id, resolved["cable_type_id"]
  end

  test "resolve_catalog_references maps the foreign key to nil when no equivalent exists" do
    source_discipline = create(:project).disciplines.find_by(code: "E")
    destination_discipline = create(:project).disciplines.find_by(code: "E")
    source_type = create(:electrical_cable_type, discipline: source_discipline)
    cable = create(:cable, cable_type: source_type)

    resolved = Copyable.resolve_catalog_references(cable, destination_discipline)

    assert_nil resolved["cable_type_id"]
  end
end
