# frozen_string_literal: true
require "test_helper"
require "helpers/controller_test_helper"
class DocumentsControllerTest < ActionController::TestCase
  include Devise::Test::ControllerHelpers
  include ControllerTestHelper

  setup do
    @nesting = :discipline
    # setup_controller_test
    # Cannot use standard setup because Document class has no module to define discipline
    setup_projects_and_users
    setup_disciplines(name: "Electrical")
    setup_accredited_users(:designer)
    setup_model_specific_data
  end

  def setup_model_specific_data
    # Set up an instance of document
    @dt = create(:doc_type, discipline: @discipline)
    @resource = create(:document, doc_type: @dt)
    # Set up an out of scope instance of document
    @other_dt = create(:doc_type, discipline: @other_discipline)
    @other_resource = create(:document, doc_type: @other_dt)
  end

  test "the project index's discipline filter shows only that discipline's documents" do
    other_discipline = @project.disciplines.where.not(id: @discipline.id).first
    elsewhere = create(:document, doc_type: create(:doc_type, discipline: other_discipline))
    sign_in_and_set_project(@team_member, @project)

    get :index, params: { project_id: @project.id, q: { discipline_code_eq: @discipline.code } }

    assert_response :success
    assert_includes assigns(:resources), @resource
    refute_includes assigns(:resources), elsewhere
  end

  test "show renders the current load list content for a data_snapshot doc type" do
    demand = create(:electrical_demand, demandable: create(:electrical_light_cct, discipline: @discipline))
    milestone = create(:compliance_strategy_step, compliance_strategy: @dt.compliance_strategy)
    issue = create(:issue, document: @resource, compliance_strategy_step: milestone)
    next_stage = create(:workflow_stage, workflow: issue.current_stage.workflow)
    transition = create(:workflow_transition, from_stage: issue.current_stage, to_stage: next_stage)
    event = issue.transition_events.create!(transition: transition, user: @accredited_user)
    issue.update!(current_stage: next_stage)
    DataSnapshot.capture_for!(event)
    sign_in_and_set_project(@accredited_user, @project)

    get :show, params: { id: @resource.id }

    assert_response :success
    assert_includes @response.body, demand.label
  end

  # A blank content_model gets discarded entirely by reject_if: :all_blank
  # (see Document's accepts_nested_attributes_for), so the save fails
  # presence validation with no data_snapshot_source built at all -
  # DocumentsController#create must build one anyway before redisplaying
  # :new, or the content_model select has nothing to render fields_for
  # against and the user is stuck with no way to fix it.
  test "create with a blank content_model still shows the content_model selector on redisplay" do
    sign_in_and_set_project @accredited_user, @project
    params = new_params.merge(document: {
      title: "Test Document",
      doc_type_id: @dt.id,
      notes: "Test document notes",
      data_snapshot_source_attributes: { content_model: "" }
    })

    assert_no_difference("Document.count") do
      post :create, params: params
    end

    assert_response :unprocessable_content
    assert_template :new
    assert_not_nil assigns(:document).data_snapshot_source
    assert_select "select[name=?]", "document[data_snapshot_source_attributes][content_model]"
  end

  test "accredited user can change the doc type of a document with no issues" do
    new_dt = create(:doc_type, discipline: @discipline, code: "NEW")
    sign_in_and_set_project @accredited_user, @project

    patch :update, params: { id: @resource.id, document: { doc_type_id: new_dt.id } }

    assert_redirected_to @resource
    @resource.reload
    assert_equal new_dt, @resource.doc_type
    assert_includes @resource.doc_number, "NEW"
  end

  test "changing the doc type of a document with an issue fails with an error" do
    create(:issue, document: @resource)
    new_dt = create(:doc_type, discipline: @discipline)
    original_number = @resource.doc_number
    sign_in_and_set_project @accredited_user, @project

    patch :update, params: { id: @resource.id, document: { doc_type_id: new_dt.id } }

    assert_response :unprocessable_content
    assert_includes @response.body,
      CGI.escapeHTML(I18n.t("activerecord.errors.models.document.attributes.doc_type.locked_after_start"))
    assert_equal original_number, @resource.reload.doc_number
  end

  test "edit form enables the doc type select only while the document has no issues" do
    sign_in_and_set_project @accredited_user, @project
    get :edit, params: { id: @resource.id }
    assert_select "select[name=?]:not([disabled])", "document[doc_type_id]"

    create(:issue, document: @resource)
    get :edit, params: { id: @resource.id }
    assert_select "select[name=?][disabled]", "document[doc_type_id]"
  end

  private

    # Set the expected params for a valid create
    def create_params
        { document:
          {
          title: 'Test Document',
          discipline_id: @discipline.id,
          doc_type_id: @dt.id,
          notes: 'Test document notes',
          data_snapshot_source_attributes: { content_model: "Electrical::Demand" }
          }
        }
    end

    # Some models have read only attributes, these need to be excluded from update tests
    # to avoid validation errors
    def update_params
        { document: 
          { 
          title: 'Test Document',
          notes: 'Test document notes'
          } 
        }
    end

    # Set an invalid resource param to test controller response
    def invalid_param
      { document: { title: "A"*51 } }
    end

    # Nominate an attribute to get changed during update tests
    def update_attribute_name
      :title
    end

    # Nominate a valid value to update the attribute to
    def updated_attribute_value
      "Revised Title"
    end
end
