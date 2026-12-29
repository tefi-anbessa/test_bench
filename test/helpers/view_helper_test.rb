require "test_helper"

class ViewHelperTest < ActionView::TestCase
  include BootstrapIconsHelper
  include BootstrapIconHelper

  Record = Struct.new(:name, :notes, :data)

  setup do
    @record = Record.new("Main pump", "Pump for the cooling water circuit", { "rating" => "pump" })
  end

  test "index_attribute shows a string unchanged when no search is in play" do
    assert_equal "Main pump", index_attribute(@record, :name)
  end

  test "index_attribute highlights the search term in a string" do
    search(name_cont: "pump")
    assert_equal "Main <mark>pump</mark>", index_attribute(@record, :name)
  end

  test "index_attribute ignores a search term for another attribute" do
    search(notes_cont: "pump")
    assert_equal "Main pump", index_attribute(@record, :name)
  end

  test "index_attribute escapes html in a string while highlighting" do
    @record.name = "<b>pump</b>"
    search(name_cont: "pump")
    assert_equal "&lt;b&gt;<mark>pump</mark>&lt;/b&gt;", index_attribute(@record, :name).to_s
  end

  test "index_attribute highlights the search term in truncated text" do
    search(notes_cont: "pump")
    assert_dom_equal %(<span title="Pump for the cooling water circuit"><mark>Pump</mark> for the cool...</span>),
      index_attribute(@record, :notes, type: :text)
  end

  test "index_attribute highlights the search term in jsonb text" do
    search(data_cont: "pump")
    assert_includes index_attribute(@record, :data, type: :jsonb), "<mark>pump</mark>"
  end

  test "index_attribute does not highlight text when no search is in play" do
    refute_includes index_attribute(@record, :notes, type: :text), "<mark>"
  end

  test "index_attribute shows a dash for a blank value" do
    blank = Struct.new(:name, :notes, :data, :size, :rating, :made_on, :made_at).new(nil, nil, {}, nil, nil, nil, nil)
    {
      name: :string, notes: :text, data: :jsonb, size: :integer,
      rating: :decimal, made_on: :date, made_at: :datetime
    }.each do |attr, type|
      assert_equal "-", index_attribute(blank, attr, type: type), "#{attr} (#{type})"
    end
    assert_equal "-", index_attribute(Record.new(""), :name), "empty string"
  end

  test "index_attribute does not show a dash for a nil boolean" do
    refute_equal "-", index_attribute(Struct.new(:active).new(nil), :active, type: :boolean)
  end

  private

  def search(**terms)
    controller.params = ActionController::Parameters.new(q: terms)
  end
end
