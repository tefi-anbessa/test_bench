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
  # Cable#cable_type_matches_discipline) - @other_resource's cable_type
  # belongs to @other_discipline, which differs from @discipline, so this
  # is expected to fail validation on copy, not succeed - unlike every
  # other tagable type, none of which has a per-discipline foreign key.
  # Same reason for undefing test_bulk_copy_retries_past_a_dud_tagable_id_
  # automatically below - it never reaches the save step this exercises.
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
end
