require "test_helper"
class TagTest < ActiveSupport::TestCase

  setup do
    # Set up project with standard disciplines
    @project = create(:project)
    @discipline = @project.disciplines.find_by(name: "Electrical")
    
    # Initialize a new tag for testing validations
    @tag = build(:tag, discipline: @discipline)
  end

  # Factory Tests
  test 'tag factory should create valid tag with no attributes provided' do
    tag = create(:tag)
    assert tag.valid?
  end
  
  test "should require unique combination of discipline, prefix, serial, and suffix" do
    project1 = create(:project)
    discipline1 = project1.disciplines.find_by(name: "Electrical")
    discipline2 = project1.disciplines.find_by(name: "Instrument")
    project2 = create(:project)
    discipline3 = project2.disciplines.find_by(name: "Electrical")

    tag1 = create(:tag, discipline: discipline1, suffix: 'X')
    
    # Same discipline, prefix, serial, and suffix should be invalid
    tag2 = build(:tag, discipline: tag1.discipline, 
                  prefix: tag1.prefix, serial: tag1.serial, suffix: tag1.suffix)
    refute tag2.valid?
    assert_includes tag2.errors[:base], I18n.t("errors.messages.taken")
    
    # Different discipline, same other attributes should be valid
    tag3 = build(:tag, discipline: discipline2, prefix: tag1.prefix, serial: tag1.serial, suffix: tag1.suffix)
    assert tag3.valid?
    
    # Different project, same discipline code, other attributes should be valid
    tag4 = build(:tag, discipline: discipline3, prefix: tag1.prefix, serial: tag1.serial, suffix: tag1.suffix)
    assert tag4.valid?
    
    # Different prefix, same other attributes should be valid
    tag5 = build(:tag, discipline: tag1.discipline, prefix: tag1.prefix + 'X', serial: tag1.serial, suffix: tag1.suffix)
    assert tag5.valid?
    
    # Different serial, same other attributes should be valid
    tag6 = build(:tag, discipline: tag1.discipline, prefix: tag1.prefix, serial: tag1.serial + 1, suffix: tag1.suffix)
    assert tag6.valid?
    
    # Different suffix, same other attributes should be valid
    tag7 = build(:tag, discipline: tag1.discipline, prefix: tag1.prefix, serial: tag1.serial, suffix: 'Y')
    assert tag7.valid?
    
    # Test empty suffix vs nil suffix are treated as the same
    tag8 = create(:tag, discipline: tag1.discipline, prefix: 'ZZ', serial: 1001, suffix: '')
    
    tag9 = build(:tag, discipline: tag8.discipline, prefix: tag8.prefix, serial: tag8.serial, suffix: nil)
    refute tag9.valid?
    assert_includes tag9.errors[:base], I18n.t("errors.messages.taken")
  end

  test "prefix should be present" do
    @tag.prefix = ""
    refute @tag.valid?
    assert_includes @tag.errors[:prefix], I18n.t("errors.messages.blank")
  end

  test "prefix should only include letters" do
    @tag.prefix = "--"
    refute @tag.valid?
    assert_includes @tag.errors[:prefix], I18n.t("activerecord.errors.models.tag.attributes.prefix.only_letters")
  end

  test "serial should be present" do
    @tag.serial = nil
    refute @tag.valid?
    assert_includes @tag.errors[:serial], I18n.t("errors.messages.blank")
  end
  
  test "serial should be between 0 and 9999" do
    @tag.serial = -1
    refute @tag.valid?
    assert_includes @tag.errors[:serial], I18n.t("errors.messages.greater_than_or_equal_to", count: 0)
    
    @tag.serial = 10000
    refute @tag.valid?
    assert_includes @tag.errors[:serial], I18n.t("errors.messages.less_than", count: 10**@tag.discipline.project.tag_serial_digits)
    
    @tag.serial = 0
    assert @tag.valid?
    
    @tag.serial = 9999
    assert @tag.valid?
  end

  test "suffix should be maximum 5 characters" do
    @tag.suffix = "a" * 6
    refute @tag.valid?
    assert_includes @tag.errors[:suffix], I18n.t("errors.messages.too_long", count: 5)
    
    @tag.suffix = "a" * 5
    assert @tag.valid?
  end

  test "service should not be too long" do
    @tag.service = "a" * 41
    refute @tag.valid?
    assert_includes @tag.errors[:service], I18n.t("errors.messages.too_long", count: 40)    
    @tag.service = "a" * 40
    assert @tag.valid?
  end

  test "project stage should be in the range 0 to 10" do
    @tag.stage = 11
    refute @tag.valid?
    assert_includes @tag.errors[:stage], I18n.t("errors.messages.less_than_or_equal_to", count: 10)
    
    @tag.stage = -1
    refute @tag.valid?
    assert_includes @tag.errors[:stage], I18n.t("errors.messages.greater_than_or_equal_to", count: 0)
    
    @tag.stage = 5
    assert @tag.valid?
  end

  test "full tag method should work on persisted tags" do
    discipline = @project.disciplines.find_by(name: "Instrument")
    tag1 = create(:tag, prefix: 'PG', serial: 1001, suffix: '', discipline: discipline)
    assert_equal "#{tag1.prefix}#{tag1.serial.to_s.rjust(Tag::FULL_TAG_DIGITS, '0')}", tag1.full_tag
  end

  test "loop id method should work on persisted and new tags" do
    discipline = @project.disciplines.find_by(name: "Instrument", code: "J")
    tag1 = create(:tag, prefix: 'PG', serial: 1001, suffix: '', discipline: discipline)
    assert_equal "#{tag1.prefix.first.upcase}#{tag1.serial.to_s.rjust(Tag::FULL_TAG_DIGITS, '0')}", tag1.loop_id
  end

  test "label is the tag in its project's presentation" do
    project = @tag.discipline.project
    @tag.assign_attributes(prefix: "PT", serial: 12, suffix: "A")
    project.assign_attributes(tag_prefix_separator: "", tag_suffix_separator: "", tag_serial_digits: 4)
    assert_equal "PT0012A", @tag.label
    project.assign_attributes(tag_prefix_separator: "-", tag_suffix_separator: ".", tag_serial_digits: 3)
    assert_equal "PT-012.A", @tag.label
    @tag.suffix = nil
    assert_equal "PT-012", @tag.label
  end

  test "label is nil without a serial" do
    @tag.serial = nil
    assert_nil @tag.label
  end

  test "long_label chains project, discipline and label with the label separator" do
    project = @tag.discipline.project
    project.label_separator = "/"
    assert_equal "#{project.code}/#{@tag.discipline.code}/#{@tag.label}", @tag.long_label
  end

  test "full_tag is the fixed-width stored key whatever the presentation" do
    @tag.discipline.project.update!(tag_prefix_separator: "-", tag_serial_digits: 3)
    @tag.update!(prefix: "PT", serial: 12, suffix: nil)
    assert_equal "PT000012", @tag.reload.full_tag
  end

  test "serial must fit the project's tag serial digits" do
    @tag.discipline.project.tag_serial_digits = 3
    @tag.serial = 1000
    assert_not @tag.valid?
    assert_includes @tag.errors[:serial], I18n.t("errors.messages.less_than", count: 1000)
    @tag.serial = 999
    @tag.valid?
    assert_empty @tag.errors[:serial]
  end

  test "parse_parts reads a tag in any presentation" do
    %w[PT-0012.A PT0012A PT000012A pt-12.A].each do |text|
      parts = Tag.parse_parts(text)
      assert_equal "PT", parts[:prefix], text
      assert_equal 12, parts[:serial], text
      assert_equal "PT000012A", parts[:full_tag].upcase, text
    end
    assert_nil Tag.parse_parts("PT")
    assert_nil Tag.parse_parts("0012")
  end

  test "parse_reference accepts bare, discipline-qualified and long_label references" do
    project = @tag.discipline.project
    code = @tag.discipline.code
    bare = Tag.parse_reference("PT-0012", project)
    assert_nil bare[:discipline_code]
    assert_equal "PT000012", bare[:full_tag]
    assert_equal code, Tag.parse_reference("#{code}-PT-0012", project)[:discipline_code]
    long = Tag.parse_reference("#{project.code}-#{code}-PT-0012", project)
    assert_equal code, long[:discipline_code]
    assert_equal "PT000012", long[:full_tag]
  end

  test "parse_reference makes spaces around the separator's symbols optional" do
    project = @tag.discipline.project
    project.label_separator = ": "
    code = @tag.discipline.code
    ["#{project.code}: #{code}: PT-0012", "#{project.code}:#{code}:PT-0012", "#{project.code} : #{code} : PT-0012"].each do |reference|
      parts = Tag.parse_reference(reference, project)
      assert_equal code, parts[:discipline_code], "expected #{reference.inspect} to be qualified"
      assert_equal "PT000012", parts[:full_tag]
    end
  end

  test "parse_reference splits a spaces-only separator on any run of spaces" do
    project = @tag.discipline.project
    project.label_separator = " "
    code = @tag.discipline.code
    parts = Tag.parse_reference("#{project.code}  #{code} PT-0012", project)
    assert_equal code, parts[:discipline_code]
    assert_equal "PT000012", parts[:full_tag]
  end

  test "parse_reference doesn't mistake a prefix for a discipline code" do
    project = @tag.discipline.project
    parts = Tag.parse_reference("PT-0012", project)
    assert_nil parts[:discipline_code]
    assert_equal "PT", parts[:prefix]
  end

  test "full_tag_search_patterns match both the typed and the padded form" do
    assert_equal ["%PT0012%", "%PT000012%"], Tag.full_tag_search_patterns("PT-0012")
    assert_equal ["%PT00%", "%PT000000%"], Tag.full_tag_search_patterns("PT-00")
    assert_equal ["%PT%"], Tag.full_tag_search_patterns("PT")
  end

  test "destroy tag should remove from discipline" do
    tag = create(:tag, discipline: @discipline)
    assert_difference('@discipline.tags.count', -1) do
      tag.destroy
    end
    refute_includes @discipline.reload.tags, tag
  end
  
  # Tagable validation tests
  test "should allow setting tagable_type without tagable_id" do
    @tag.tagable_type = 'Cable'
    @tag.tagable_id = nil
    assert @tag.valid?
  end
  
  test "should validate tagable_type against allowed types" do
    @tag.tagable_type = 'InvalidType'
    refute @tag.valid?
    assert_includes @tag.errors[:tagable_type], I18n::t("errors.messages.inclusion")
  end

  test "should allow a tagable_type backed by this discipline's own module" do
    @tag.tagable_type = 'Cable'
    assert @tag.valid?
  end

  test "should reject a tagable_type backed by a different discipline's module" do
    @tag.tagable_type = 'Instrument::PressureGauge'
    refute @tag.valid?
    assert_includes @tag.errors[:tagable_type],
      I18n.t("activerecord.errors.models.tag.attributes.tagable_type.discipline_mismatch")
  end

  test "should reject any tagable_type on a discipline with no backing module" do
    process_discipline = @project.disciplines.find_by(name: "Process")
    tag = build(:tag, discipline: process_discipline, tagable_type: 'Cable')
    refute tag.valid?
    assert_includes tag.errors[:tagable_type],
      I18n.t("activerecord.errors.models.tag.attributes.tagable_type.discipline_mismatch")
  end

  test "discipline should be readonly after creation" do
    tag = create(:tag, :unique_tag, discipline: @discipline)
    other_discipline = @project.disciplines.find_by(name: "Instrument")
    assert_raises(ActiveRecord::ReadonlyAttributeError) do
      tag.update(discipline: other_discipline)
    end
  end

  test "should allow creating tagable type with existing tag" do
    # First create a tag with type but no tagable
    tag = create(:tag, :unique_tag, prefix: 'EC', discipline: @discipline, 
              tagable_type: 'Cable', tagable_id: nil)
    assert tag.valid?
    
    # Now create a cable using this tag
    assert_difference 'Cable.count', 1 do
      cable = create(:cable, tag: tag)
      assert_equal tag.reload.tagable, cable
    end
  end
  
  test "should prevent changing tagable association once set" do
    # Create a cable with a tag
    tag = create(:tag, :unique_tag, prefix: 'EC', discipline: @discipline)
    cable = create(:cable, tag: tag)
    assert_equal cable, tag.tagable
    # motor = create(:motor, tag: tag)
    # refute tag.valid?
    # tag.tagable_type = 'CableType'
    # Try to change to a different tagable by assignment
    tag.tagable_id = 999
    tag.save
    refute tag.valid?
    assert_includes tag.errors[:base], I18n::t("activerecord.errors.models.tag.attributes.tagable_type.change_tagable")

    #test again using update
    tag.reload
    tag.update(tagable: build(:cable))
    refute tag.valid?
    assert_includes tag.errors[:base], I18n::t("activerecord.errors.models.tag.attributes.tagable_type.change_tagable")
  end
  
  test "should prevent assigning tagable that's already associated with a tag" do
    # Create a cable with a tag
    tag = create(:tag, :unique_tag, prefix: 'EC', discipline: @discipline)
    cable = create(:cable, tag: tag)
    assert_equal cable, tag.tagable
    # Create a new tag with no association
    new_tag = build(:tag, :unique_tag, prefix: 'EC', discipline: @discipline)

    # Try to associate the new tag with existing tagable by assignment
    new_tag.tagable = cable
    refute new_tag.valid?
    assert_includes new_tag.errors[:tagable], 
        I18n::t("activerecord.errors.custom.already_associated", 
              child: cable.class.model_name.human,
              parent: tag.class.model_name.human)
    tag.reload
    assert_equal cable, tag.tagable

    # Try the same using update method
    new_tag.update(tagable: cable)
    refute new_tag.valid?
    assert_includes new_tag.errors[:tagable], 
        I18n::t("activerecord.errors.custom.already_associated", 
              child: cable.class.model_name.human,
              parent: tag.class.model_name.human)
    assert_equal cable, tag.tagable
    refute new_tag.persisted?
  end
  
  test "should allow creating tagable with existing tag" do
    # First create a tag with type but no tagable
    tag = create(:tag, discipline: @discipline, 
              tagable_type: 'Cable', tagable_id: nil)
    
    # Now create a cable using this tag
    assert_difference 'Cable.count', 1 do
      cable = Cable.create!(
        tag: tag,
        cable_type: create(:electrical_cable_type, discipline: tag.discipline)
      )
      assert_equal tag.reload.tagable, cable
    end
  end
  
  test "should nullify both type and id when associated tagable is destroyed" do
    tag = create(:tag, :unique_tag, prefix: 'EC', discipline: @discipline)
    cable = create(:cable, tag: tag)
    
    # Store the cable id before destruction
    cable_id = cable.id
    
    # Destroy the cable - should trigger dependent: :nullify
    assert_difference('Cable.count', -1) do
      cable.destroy
    end
    
    # Verify cable is actually destroyed
    assert_raises(ActiveRecord::RecordNotFound) { Cable.find(cable_id) }
    
    # Verify tag's associations are nullified
    tag.reload
    assert_nil tag.tagable
    assert_nil tag.tagable_type
    assert_nil tag.tagable_id
  end
  
  test "should handle invalid tagable type gracefully" do
    @tag.tagable_type = 'NonExistentModel'
    @tag.tagable_id = 1
    
    refute @tag.valid?
    assert_includes @tag.errors[:tagable_type], I18n::t("errors.messages.inclusion")
  end
  
  test "destroy discipline should destroy associated tags" do
    # Create a new discipline with a single tag for this test
    test_discipline = create(:discipline, name: "Test", project: @project)
    create(:tag, discipline: test_discipline, 
                 prefix: 'X', serial: 1, suffix: nil, service: 'Test Tag')
    
    # Verify the tag exists
    assert_equal 1, test_discipline.tags.count
    
    # Destroy the discipline and verify all its tags are destroyed
    assert_difference('Tag.count', -1) do
      test_discipline.destroy
    end
  end

  # Tag prefix parser tests
  test "tag prefix parser isa51 should be correct" do
    @discipline.prefix_schema = { name: 'isa51' }
    tag = create(:tag, discipline: @discipline, prefix: 'AFL')
    parts = tag.prefix_parts
    assert_equal 'A', parts[:measured_variable]
    assert_equal 'F', parts[:modifier]
    assert_equal 'L', parts[:readout_function]
    assert_nil parts[:output_function]
    assert_nil parts[:modifier_function]

    tag = create(:tag, discipline: @discipline, prefix: 'WAHH')
    parts = tag.prefix_parts
    assert_equal 'W', parts[:measured_variable]
    assert_equal 'A', parts[:readout_function]
    assert_equal 'HH', parts[:modifier_function]
    assert_nil parts[:modifier]
    assert_nil parts[:output_function]
  end

  # isa51 letters S, X, Y, Z can be either a modifier or a function - the parser
  # must look ahead at the next character to decide which. Uses an inline custom
  # schema (rather than Constants.prefix_schemata) so this doesn't depend on the
  # real ISA51 letter assignments, only on the ambiguity the parser must resolve.
  def isa51_ambiguous_schema
    {
      name: 'custom_isa51_ambiguous', type: 'isa51',
      measured_variable: { 'A' => 'Analysis' },
      modifier: { 'S' => 'Safety' },
      readout_function: { 'L' => 'Light' },
      output_function: { 'S' => 'Switch', 'T' => 'Transmit' },
      modifier_function: { 'H' => 'High' }
    }
  end

  test "tag prefix parser isa51 should resolve S as modifier when a valid function follows" do
    @discipline.prefix_schema = isa51_ambiguous_schema
    tag = create(:tag, discipline: @discipline, prefix: 'AST')
    parts = tag.prefix_parts
    assert_equal 'A', parts[:measured_variable]
    assert_equal 'S', parts[:modifier]
    assert_equal 'T', parts[:output_function]
    assert_nil parts[:readout_function]
    assert_nil parts[:modifier_function]
  end

  test "tag prefix parser isa51 should reinterpret S as the function when no valid function follows" do
    @discipline.prefix_schema = isa51_ambiguous_schema
    tag = create(:tag, discipline: @discipline, prefix: 'AS')
    parts = tag.prefix_parts
    assert_equal 'A', parts[:measured_variable]
    assert_nil parts[:modifier]
    assert_equal 'S', parts[:output_function]
    assert_nil parts[:readout_function]
  end

  test "tag prefix parser isa51 should return nil for a non-conforming prefix" do
    @discipline.prefix_schema = isa51_ambiguous_schema
    # 'Z' is not a valid measured_variable in this schema
    tag = create(:tag, discipline: @discipline, prefix: 'ZL')
    assert_nil tag.prefix_parts

    # 'A' is a valid measured_variable, but 'X' is neither a modifier nor a function
    tag2 = create(:tag, discipline: @discipline, prefix: 'AX')
    assert_nil tag2.prefix_parts
  end

  test "tag prefix parser dim1 should be correct" do
    @discipline.prefix_schema = {
      name: 'custom_dim1', type: 'dim1',
      prefix: { 'PM' => 'Pump Motor', 'JB' => 'Junction Box' }
    }
    tag = create(:tag, discipline: @discipline, prefix: 'PM')
    assert_equal({ prefix: 'PM' }, tag.prefix_parts)
  end

  test "tag prefix parser dim1 should return nil for a prefix not in the schema" do
    @discipline.prefix_schema = {
      name: 'custom_dim1', type: 'dim1',
      prefix: { 'PM' => 'Pump Motor', 'JB' => 'Junction Box' }
    }
    tag = create(:tag, discipline: @discipline, prefix: 'ZZ')
    assert_nil tag.prefix_parts
  end

  test "tag prefix parser dim2 should be correct" do
    @discipline.prefix_schema = {
      name: 'custom_dim2', type: 'dim2',
      part1: { 'P' => 'Pump' }, part2: { 'M' => 'Motor' }
    }
    tag = create(:tag, discipline: @discipline, prefix: 'PM')
    parts = tag.prefix_parts
    assert_equal 'P', parts[:part1]
    assert_equal 'M', parts[:part2]
  end

  test "tag prefix parser dim2 should allow an optional part2" do
    @discipline.prefix_schema = {
      name: 'custom_dim2', type: 'dim2',
      part1: { 'P' => 'Pump' }, part2: { 'M' => 'Motor' }
    }
    tag = create(:tag, discipline: @discipline, prefix: 'P')
    parts = tag.prefix_parts
    assert_equal 'P', parts[:part1]
    assert_nil parts[:part2]
  end

  test "tag prefix parser dim2 should return nil when part1 does not match the schema" do
    @discipline.prefix_schema = {
      name: 'custom_dim2', type: 'dim2',
      part1: { 'P' => 'Pump' }, part2: { 'M' => 'Motor' }
    }
    tag = create(:tag, discipline: @discipline, prefix: 'X')
    assert_nil tag.prefix_parts
  end

  test "tag prefix parser default should just return the raw prefix" do
    @discipline.prefix_schema = { name: 'custom_default', type: 'default' }
    tag = create(:tag, discipline: @discipline, prefix: 'ABCDEF')
    assert_equal({ prefix: 'ABCDEF' }, tag.prefix_parts)
  end

  test "tag prefix parser should return nil when the tag has no prefix" do
    tag = create(:tag, discipline: @discipline, prefix: 'AAA')
    tag.prefix = nil
    assert_nil tag.prefix_parts
  end

  test "tag prefix parser should return nil when the discipline has no prefix schema" do
    tag = create(:tag, discipline: @discipline, prefix: 'BBB')
    tag.discipline.prefix_schema = nil
    assert_nil tag.prefix_parts
  end

  # When changing an invalid tagable, tagable_id should be reset.
  test "changing an invalid tagable should reset tagable_id" do
    # Create a valid tagable + tag
    light_cct = create(:electrical_light_cct, discipline: @discipline)
    tag = light_cct.tag

    original_id = tag.tagable_id

    # Break the association at the DB level (skip callbacks)
    tag.update_column(:tagable_type, 'InvalidType')
    tag.reload

    # Accessing tagable should now raise
    assert_raises(NameError) { tag.tagable }

    # Now update tagable_type back to a valid type
    tag.update!(tagable_type: 'Electrical::LightCct')

    # Callback should have cleared the stale FK
    assert_nil tag.tagable_id

    # And ensure it's actually changed
    refute_equal original_id, tag.tagable_id
  end

  test "tag parent cannot reference itself" do
    @tag.parent = @tag
    refute @tag.valid?
    assert_includes @tag.errors[:parent], I18n::t("activerecord.errors.custom.self_reference")
  end

  test "tag parent cannot create circular reference" do
    child = create(:tag, discipline: @discipline)
    child.update!(parent: @tag)
    @tag.parent = child
    refute @tag.valid?
    assert_includes @tag.errors[:parent], I18n::t("activerecord.errors.custom.circular_reference")
  end

  test "tag parent cannot be in a different project" do
    other_project = create(:project)
    other_discipline = other_project.disciplines.find_by(name: "Electrical")
    other_tag = create(:tag, :unique_tag, discipline: other_discipline)
    @tag.parent = other_tag
    refute @tag.valid?
    assert_includes @tag.errors[:parent], I18n::t("activerecord.errors.custom.cross_scope_reference", scope_name: Project.model_name.human)
  end

  # Exportable (see app/models/concerns/exportable.rb)
  test "export_scope is the discipline's own tags" do
    @tag.save!
    other = create(:tag, discipline: @project.disciplines.find_by(name: "Mechanical"))
    scope = Tag.export_scope(@discipline)
    assert_includes scope, @tag
    refute_includes scope, other
  end
end
