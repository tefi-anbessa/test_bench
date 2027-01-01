# frozen_string_literal: true
require "test_helper"
require "helpers/tagable_controller_tests"
class CablesControllerTest < ActionController::TestCase
  include TagableControllerTests
  include Devise::Test::ControllerHelpers
  tests TagablesController

  def tagable_type
    "Cable"
  end

  # Cable is bare/core - shared by more than one discipline's module - so
  # it has no module of its own to derive a discipline name from. Test it
  # under Electrical, same as before the move.
  def discipline_name_for_tagable_tests
    "Electrical"
  end

  setup do
    setup_tagables_controller_test
    setup_model_specific_data
  end

  def setup_model_specific_data
    @cable_type = create(:electrical_cable_type, discipline: @discipline)
  end

  # Set the expected params for a valid resource create
  def create_params
    {
      cable_type_id: @cable_type.id,
      route_length: 10.0,
      vertical_allowance: 5.0,
      termination_allowance: 5.0,
      start_mark: 1,
      end_mark: 21,
      notes: 'Test cable'
    }
  end

  # Set invalid resource params for tests
  def invalid_param
      { cable_type_id: nil }
  end

  def update_attribute_name
    :route_length
  end

  # Nominate a value to update the attribute to
  def updated_attribute_value
    15.0
  end

  # A DB-level unique violation (index_tags_on_tagable_unique) can still
  # happen even though no normal creation path leaves an orphan today -
  # see ApplicationController#save_past_dud_keys. Reproduces the
  # condition directly (an orphaned tag, plus a sequence primed to
  # reissue its tagable_id) rather than depending on any particular
  # database's history.
  test "a single DB-level tagable_id collision is retried past automatically" do
    sign_in_and_set_project(@accredited_user, @project)
    orphan_tagable_id = Cable.maximum(:id).to_i + 1
    Tag.insert({ discipline_id: @discipline.id, prefix: "OR", serial: 9999, suffix: "",
      service: "orphan", stage: 1, tagable_type: "Cable", tagable_id: orphan_tagable_id,
      created_at: Time.current, updated_at: Time.current })
    ActiveRecord::Base.connection.execute(
      "SELECT setval('cables_id_seq', #{orphan_tagable_id - 1}, true)"
    )

    retry_limit = ApplicationController::RECORD_NOT_UNIQUE_RETRY_LIMIT
    expected_log = "Retrying save after a DB-level unique-constraint collision " \
      "(attempt 1/#{retry_limit}) - colliding key: (tagable_type, tagable_id) = (Cable, #{orphan_tagable_id})"
    assert_logs(expected_log, :warn) do
      assert_difference("Cable.count", 1) do
        post :create, params: params_with_new_tag
      end
    end
    assert_response :redirect
    created_cable = Cable.order(:id).last
    assert_not_equal orphan_tagable_id, created_cable.id
  end

  # Plants one more consecutive dud id than
  # ApplicationController::RECORD_NOT_UNIQUE_RETRY_LIMIT allows, so every
  # retry - not just the first attempt - collides and the limit is
  # genuinely exhausted, rather than happening to succeed on retry 1.
  test "exhausting the retry limit still renders the conflict page, not a 500" do
    sign_in_and_set_project(@accredited_user, @project)
    retry_limit = ApplicationController::RECORD_NOT_UNIQUE_RETRY_LIMIT
    orphan_tagable_id = Cable.maximum(:id).to_i + 1
    (0..retry_limit).each do |offset|
      Tag.insert({ discipline_id: @discipline.id, prefix: "OR", serial: 9000 + offset, suffix: "",
        service: "orphan", stage: 1, tagable_type: "Cable", tagable_id: orphan_tagable_id + offset,
        created_at: Time.current, updated_at: Time.current })
    end
    ActiveRecord::Base.connection.execute(
      "SELECT setval('cables_id_seq', #{orphan_tagable_id - 1}, true)"
    )

    expected_log = "ActiveRecord::RecordNotUnique raised - " \
      "colliding key: (tagable_type, tagable_id) = (Cable, #{orphan_tagable_id + retry_limit}), " \
      "Controller: tagables, Action: create, User: #{@accredited_user.id}"
    assert_logs(expected_log, :error) do
      assert_no_difference("Cable.count") do
        post :create, params: params_with_new_tag
      end
    end
    assert_response :conflict
    assert_match I18n.t('errors.conflict.record_not_unique'), flash[:alert]
  end

  # cable_type_id is scoped to one specific discipline (see
  # Cable#cable_type_matches_discipline) - unlike every other tagable
  # type, none of which has a per-discipline foreign key.
  # Copyable.resolve_catalog_references (app/models/concerns/copyable.rb)
  # re-resolves it against an equivalent cable type in @discipline's own
  # catalog, by spec match, rather than carrying the source id across -
  # see the two "...when one exists"/"...when none exists" test pairs
  # below for the two outcomes that leaves. @other_resource's cable_type
  # (fixture default spec, random Faker notes) has no such equivalent in
  # @discipline by default, so this redefinition of the shared "bulk copy
  # succeeds" test still expects failure - it's exercising the "no
  # equivalent" branch specifically, not a leftover gap. Same reason for
  # undefing test_bulk_copy_retries_past_a_dud_tagable_id_automatically
  # below - it never reaches the save step this exercises.
  undef :test_accredited_user_can_bulk_copy_selected_resources_from_another_project
  undef :test_bulk_copy_retries_past_a_dud_tagable_id_automatically
  def test_accredited_user_can_bulk_copy_selected_resources_from_another_project
    sign_in_and_set_project(@accredited_user_both_projects, @project)
    assert_no_difference("#{resource_class}.count") do
      post :create_copies, params: { discipline_id: @discipline.id, tagable_type: tagable_type,
        source_discipline_id: @other_discipline.id, tag_ids: [@other_tag.id] }
    end
    assert_redirected_to discipline_tagables_path(@discipline, tagable_type: tagable_type)
    assert_match(/could not be copied/, flash[:alert])
  end

  # Builds a cable type in @discipline with the exact same spec as
  # @other_resource's own (minus the generated/derived columns Copyable
  # excludes - see CableType.copy_match_excluded_attributes) - the "an
  # equivalent already exists" case the test above deliberately isn't.
  def matching_destination_cable_type(source_cable_type)
    create(:electrical_cable_type, discipline: @discipline, notes: source_cable_type.notes,
      primary_role: source_cable_type.primary_role, groups: source_cable_type.groups,
      construction: source_cable_type.construction, conductor_material: source_cable_type.conductor_material,
      csa: source_cable_type.csa, insulation: source_cable_type.insulation, bedding: source_cable_type.bedding,
      armour: source_cable_type.armour, sheath: source_cable_type.sheath,
      temperature_rating: source_cable_type.temperature_rating, voltage_rating: source_cable_type.voltage_rating,
      fire_protection: source_cable_type.fire_protection, bedding_od: source_cable_type.bedding_od,
      overall_od: source_cable_type.overall_od)
  end

  test "bulk copy resolves cable_type to its equivalent in the destination discipline when one exists" do
    sign_in_and_set_project(@accredited_user_both_projects, @project)
    @other_tag.update_columns(prefix: "ZZ")
    matching_type = matching_destination_cable_type(@other_resource.cable_type)
    assert_difference("Cable.count", 1) do
      post :create_copies, params: { discipline_id: @discipline.id, tagable_type: tagable_type,
        source_discipline_id: @other_discipline.id, tag_ids: [@other_tag.id] }
    end
    assert_redirected_to discipline_tagables_path(@discipline, tagable_type: tagable_type)
    assert_equal matching_type, Cable.order(:id).last.cable_type
  end

  test "single copy resolves cable_type to its equivalent in the destination discipline when one exists" do
    sign_in_and_set_project(@accredited_user_both_projects, @project)
    matching_type = matching_destination_cable_type(@other_resource.cable_type)
    get :new, params: { discipline_id: @discipline.id, tagable_type: tagable_type, copy_from_tag_id: @other_tag.id }
    assert_response :success
    assert_equal matching_type.id, assigns(resource_class.model_name.element).cable_type_id
  end

  test "single copy leaves cable_type unset when no equivalent exists in the destination discipline" do
    sign_in_and_set_project(@accredited_user_both_projects, @project)
    get :new, params: { discipline_id: @discipline.id, tagable_type: tagable_type, copy_from_tag_id: @other_tag.id }
    assert_response :success
    assert_nil assigns(resource_class.model_name.element).cable_type_id
  end

  # from/to are optional polymorphic references to another specific
  # tagable instance, not a catalog entry - Copyable excludes them from
  # Cable::IMPORTABLE_ATTRIBUTES (see app/models/cable.rb) so they never
  # get blindly copied across a project boundary, unlike cable_type_id
  # above, which IS resolved to a destination equivalent.
  test "single copy leaves from/to unset rather than pointing at the source project's own tagable" do
    @other_resource.update_columns(from_type: "Cable", from_id: @resource.id, to_type: "Cable", to_id: @resource.id)
    sign_in_and_set_project(@accredited_user_both_projects, @project)
    get :new, params: { discipline_id: @discipline.id, tagable_type: tagable_type, copy_from_tag_id: @other_tag.id }
    assert_response :success
    new_cable = assigns(resource_class.model_name.element)
    assert_nil new_cable.from_id
    assert_nil new_cable.to_id
  end

  test "bulk copy leaves from/to unset rather than pointing at the source project's own tagable" do
    @other_resource.update_columns(from_type: "Cable", from_id: @resource.id, to_type: "Cable", to_id: @resource.id)
    @other_tag.update_columns(prefix: "ZZ")
    matching_destination_cable_type(@other_resource.cable_type)
    sign_in_and_set_project(@accredited_user_both_projects, @project)
    assert_difference("Cable.count", 1) do
      post :create_copies, params: { discipline_id: @discipline.id, tagable_type: tagable_type,
        source_discipline_id: @other_discipline.id, tag_ids: [@other_tag.id] }
    end
    created = Cable.order(:id).last
    assert_nil created.from_id
    assert_nil created.to_id
  end

  # from/to are polymorphic (Electrical::Circuit or Electrical::Demand -
  # see Cable#safe_connection_types), and neither target has a tag one
  # hop away - see Cable.full_tag_ransacker_sql's own comment. These
  # prove the from_full_tag/to_full_tag ransackers actually resolve real
  # tag values at the DB level for both branches, not just that the
  # sort_link/search_field elements render (issue #29/#41).
  test "index sorts cables by the full tag of their from/to association" do
    switchboard = create(:electrical_switchboard, :with_circuits, circuits_count: 1,
      tag: create(:tag, :unique_tag, prefix: "AB", discipline: @discipline))
    circuit = switchboard.circuits.first
    motor = create(:electrical_motor, tag: create(:tag, :unique_tag, prefix: "ZZ", discipline: @discipline))
    demand = create(:electrical_demand, demandable: motor)

    cable_via_circuit = create(:cable, discipline: @discipline, from: circuit)
    cable_via_demand = create(:cable, discipline: @discipline, from: demand)

    sign_in_and_set_project(@accredited_user, @project)
    get :index, params: { discipline_id: @discipline.id, tagable_type: tagable_type, q: { s: "from_full_tag asc" } }
    assert_response :success
    ids = assigns(:cables).map(&:id)
    assert_operator ids.index(cable_via_circuit.id), :<, ids.index(cable_via_demand.id)
  end

  test "index searches cables by the full tag of their from/to association" do
    switchboard = create(:electrical_switchboard, :with_circuits, circuits_count: 1,
      tag: create(:tag, :unique_tag, prefix: "AB", discipline: @discipline))
    circuit = switchboard.circuits.first
    cable_via_circuit = create(:cable, discipline: @discipline, from: circuit)

    sign_in_and_set_project(@accredited_user, @project)
    get :index, params: { discipline_id: @discipline.id, tagable_type: tagable_type, q: { from_full_tag_cont: "AB" } }
    assert_response :success
    assert_equal [cable_via_circuit.id], assigns(:cables).map(&:id)
  end

  test "index searches cables by a from tag typed in the project's presentation" do
    @project.update!(tag_prefix_separator: "-", tag_serial_digits: 3)
    switchboard = create(:electrical_switchboard, :with_circuits, circuits_count: 1,
      tag: create(:tag, prefix: "AB", serial: 7, suffix: nil, discipline: @discipline))
    other_switchboard = create(:electrical_switchboard, :with_circuits, circuits_count: 1,
      tag: create(:tag, prefix: "AB", serial: 70, suffix: nil, discipline: @discipline))
    cable_via_circuit = create(:cable, discipline: @discipline, from: switchboard.circuits.first)
    create(:cable, discipline: @discipline, from: other_switchboard.circuits.first)

    sign_in_and_set_project(@accredited_user, @project)
    get :index, params: { discipline_id: @discipline.id, tagable_type: tagable_type, q: { from_full_tag_cont: "AB-007" } }
    assert_response :success
    assert_equal [cable_via_circuit.id], assigns(:cables).map(&:id)
  end
end
