# frozen_string_literal: true

require "test_helper"
require "helpers/nested_resource_model_tests"
require "helpers/model_test_macros"
class DocumentTest < ActiveSupport::TestCase
  include NestedResourceModelTests
  include ModelTestMacros

  # Document reaches its discipline/project indirectly through doc_type
  # (see Document's own NESTED_SCOPES) and this test's own setup doesn't
  # use setup_common_test_data, so @parent is never set here.
  undef_method :test_destroying_parent_destroys_resource

  def setup
    @project = create(:project)
    @discipline = @project.disciplines.find_by(name: 'Electrical')
    @dt = create(:doc_type, discipline: @discipline, code: "DOC", name: "Test Document Type")
    @resource = create(:document, doc_type: @dt)
  end

  test_ransackable_search(:title)
  test_ransackable_association_search(:discipline, :notes)

  test "title must be present" do
    @resource.title = nil
    refute @resource.valid?
    assert_includes @resource.errors[:title], I18n.t("errors.messages.blank")
  end

  test "title must not be too long" do
    @resource.title = "a" * 51
    refute @resource.valid?
    assert_includes @resource.errors[:title], I18n.t("errors.messages.too_long", count: 50)
  end

  test "document number is correctly generated" do
    # Find the expected serial number of the new document.
    # This test could fail due to race condition with parallel tests...
    serial = Document.where(doc_type: @dt).maximum(:serial) || 0
    serial += 1
    # Create a document and verify the doc_number format
    doc = create(:document, doc_type: @dt)
    
    # Use the same logic as the model to generate expected format
    separator = Constants.documents.separator
    digits = Constants.documents.serial_digits
    expected_format = "#{@discipline.project.label}#{separator}#{@discipline.code}#{separator}#{@dt.code}#{separator}#{serial.to_s.rjust(digits, '0')}"
    
    assert_equal expected_format, doc.doc_number
    assert_equal serial, doc.serial
  end

  test "data_snapshot_source must be present for a data_snapshot doc type" do
    @resource.data_snapshot_source = nil
    refute @resource.valid?
    assert_includes @resource.errors[:data_snapshot_source], I18n.t("errors.messages.blank")
  end

  test "data_snapshot_source must be absent for a file doc type" do
    file_dt = create(:doc_type, discipline: @discipline, storage_type: :file)
    document = build(:document, doc_type: file_dt,
      data_snapshot_source: build(:data_snapshot_source))

    refute document.valid?
    assert_includes document.errors[:data_snapshot_source], I18n.t("errors.messages.present")
  end

  test "content_model and content_model_class delegate to data_snapshot_source" do
    assert_equal "Electrical::Demand", @resource.content_model
    assert_equal Electrical::Demand, @resource.content_model_class
  end

  test "content_model is nil for a file doc type with no data_snapshot_source" do
    file_dt = create(:doc_type, discipline: @discipline, storage_type: :file)
    document = create(:document, doc_type: file_dt)

    assert_nil document.content_model
  end

  test "issue_in_progress? is false when the document has no issues" do
    refute @resource.issue_in_progress?
  end

  test "issue_in_progress? is false once an issue has reached a terminal stage" do
    # The compliance_strategy_step factory's default workflow is a single
    # stage with no outgoing transitions - immediately terminal.
    create(:issue, document: @resource)
    refute @resource.issue_in_progress?
  end

  test "issue_in_progress? is true while an issue still has somewhere left to go" do
    issue = create(:issue, document: @resource)
    create(:workflow_transition, from_stage: issue.current_stage,
      to_stage: create(:workflow_stage, workflow: issue.effective_workflow))

    assert @resource.issue_in_progress?
  end

  test "doc type can change while the document has no issues, renumbering it in the new doc type" do
    new_doc_type = create(:doc_type, discipline: @discipline, code: "NEW")
    create(:document, doc_type: new_doc_type)

    assert @resource.update(doc_type: new_doc_type)

    separator = Constants.documents.separator
    digits = Constants.documents.serial_digits
    assert_equal 2, @resource.serial
    assert_equal "#{@project.label}#{separator}#{@discipline.code}#{separator}NEW#{separator}#{2.to_s.rjust(digits, '0')}",
      @resource.doc_number
  end

  test "doc type cannot change once the document has an issue" do
    create(:issue, document: @resource)
    new_doc_type = create(:doc_type, discipline: @discipline)
    original_number = @resource.doc_number

    refute @resource.update(doc_type: new_doc_type)
    assert_includes @resource.errors[:doc_type],
      I18n.t("activerecord.errors.models.document.attributes.doc_type.locked_after_start")
    assert_equal original_number, @resource.reload.doc_number
  end

  test "doc type cannot change to one in another discipline" do
    other_discipline = @project.disciplines.where.not(id: @discipline.id).first
    other_doc_type = create(:doc_type, discipline: other_discipline)

    refute @resource.update(doc_type: other_doc_type)
    assert_includes @resource.errors[:doc_type],
      I18n.t("activerecord.errors.models.document.attributes.doc_type.discipline_mismatch")
  end

  test "updating other attributes leaves the document number unchanged" do
    original_number = @resource.doc_number

    assert @resource.update(title: "Retitled")
    assert_equal original_number, @resource.reload.doc_number
  end

  # Exportable (see app/models/concerns/exportable.rb) - the discipline is
  # reached through the document's doc type.
  test "export_scope is the discipline's own documents" do
    other = create(:document, discipline: @project.disciplines.find_by(name: "Mechanical"))
    scope = Document.export_scope(@discipline)
    assert_includes scope, @resource
    refute_includes scope, other
  end
end
