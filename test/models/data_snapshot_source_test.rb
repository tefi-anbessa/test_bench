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

  test "content_model must be one of the registered Exportable classes" do
    @resource.content_model = "Electrical::Circuit"
    refute @resource.valid?
    assert_includes @resource.errors[:content_model], I18n.t("errors.messages.inclusion")
  end

  test "content_model_class resolves the stored class name to its real class" do
    assert_equal Electrical::Demand, @resource.content_model_class
  end

  test "content_model_label reuses the named Exportable class's own index page title" do
    assert_equal "Load List", DataSnapshotSource.content_model_label("Electrical::Demand")
    assert_equal "Switchboards", DataSnapshotSource.content_model_label("Electrical::Switchboard")
    assert_equal "", DataSnapshotSource.content_model_label(nil)
  end

  test "content_model_options pairs every registered class with its label" do
    assert_includes DataSnapshotSource.content_model_options, ["Load List", "Electrical::Demand"]
    assert_includes DataSnapshotSource.content_model_options, ["Switchboards", "Electrical::Switchboard"]
  end

  test "content_model can be changed before any issue of this document exists" do
    @resource.content_model = "Electrical::Switchboard"
    assert @resource.valid?
  end

  test "content_model cannot be changed once any issue of this document has started progressing" do
    create(:issue, document: @document)
    # Force the dirty flag directly via Rails' own public dirty-tracking
    # API, rather than actually reassigning to the other valid
    # content_model - the point here is the immutability guard firing on
    # any change, not what it's changed to.
    @resource.content_model_will_change!
    refute @resource.valid?
    assert_includes @resource.errors[:content_model],
      I18n.t("activerecord.errors.models.data_snapshot_source.attributes.content_model.locked_after_start")
  end
end
