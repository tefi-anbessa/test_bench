require "test_helper"

class DataSnapshotSourceTest < ActiveSupport::TestCase
  def setup
    @document = create(:document) # default doc_type storage_type: data_snapshot
    @resource = @document.data_snapshot_source
  end

  test "setup is valid" do
    assert @resource.valid?
    assert @resource.persisted?
  end

  test "content_model must be present" do
    @resource.content_model = nil
    refute @resource.valid?
    assert_includes @resource.errors[:content_model], I18n.t("errors.messages.blank")
  end

  test "content_model_class resolves the enum value to its real class" do
    assert_equal Electrical::Demand, @resource.content_model_class
  end

  test "content_model can be changed before any issue of this document exists" do
    @resource.content_model = "electrical_demand"
    assert @resource.valid?
  end

  test "content_model cannot be changed once any issue of this document has started progressing" do
    create(:issue, document: @document)
    # Only one valid content_model exists so far (see
    # DataSnapshotSource::CONTENT_MODEL_CLASSES) - force the dirty flag
    # directly via Rails' own public dirty-tracking API rather than
    # reassigning to a second value that doesn't exist yet.
    @resource.content_model_will_change!
    refute @resource.valid?
    assert_includes @resource.errors[:content_model],
      I18n.t("activerecord.errors.models.data_snapshot_source.attributes.content_model.locked_after_start")
  end
end
