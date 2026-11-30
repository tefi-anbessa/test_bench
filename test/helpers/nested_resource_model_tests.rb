# frozen_string_literal: true

# Generic model test setup/patterns for a resource nested one level under a
# single parent - project, discipline, tag, document, issue, or none (the
# same nesting options the scaffold generator's --nesting option supports).
# Include this in a model test and setup_common_test_data builds whichever
# parent chain the model actually needs, detected from its own
# NESTED_SCOPES constant - :tagable models use TagableModelTests instead.
require 'helpers/test_setup_helpers'
module NestedResourceModelTests
  extend ActiveSupport::Concern
  include TestSetupHelpers

  # Builds only the parent chain the model under test actually needs:
  # nothing for :none, @project for :project, @project+@discipline for
  # :discipline, and @project+@discipline+@tag/@document/@issue for the
  # remaining options. @parent is always set to the immediate nesting
  # parent (nil for :none), for setup_model_specific_data to attach to.
  def setup_common_test_data
    nesting = model_nesting
    return if nesting == :none

    @project = create(:project, title: "#{resource_class} Model Test")
    return @parent = @project if nesting == :project

    @discipline = @project.disciplines.find_by(name: resource_class.module_parent_name) ||
      @project.disciplines.first
    return @parent = @discipline if nesting == :discipline

    case nesting
    when :tag
      @parent = @tag = create(:tag, :unique_tag, discipline: @discipline)
    when :document
      @parent = @document = create(:document, discipline: @discipline)
    when :issue
      @document = create(:document, discipline: @discipline)
      @parent = @issue = create(:issue, document: @document)
    end
  end

  # Common test patterns used for all model tests
  def test_common_setup_is_valid
    [@project, @discipline, @tag, @document, @issue].compact.each do |record|
      assert record.valid?
      assert record.persisted?
    end
  end

  # Ensure specific model test has created @resource instance variable
  def test_model_specific_setup_is_valid
    assert @resource.valid?
    assert @resource.persisted?
  end

  def test_factory_default_should_create_resource_with_valid_attributes
    new_resource = build(@resource.class.model_name.singular)
    assert new_resource.valid?
  end

  def test_should_create_resource
    assert_difference '@resource.class.count', 1 do
      create(@resource.class.model_name.singular)
    end
  end

  def test_destroy_resource
    assert_difference '@resource.class.count', -1 do
      @resource.destroy
    end
  end

  # Destroying the nesting parent should cascade and destroy @resource too
  # (the generator always adds dependent: :destroy for the nesting
  # association's reverse has_many). A model that doesn't cascade this way
  # - :none nesting, or an irregular/multi-level nesting that doesn't set
  # @parent itself - is a real exception: undef_method this test in that
  # model's own test class rather than skipping it silently here.
  def test_destroying_parent_destroys_resource
    id = @resource.id
    @parent.destroy
    refute @resource.class.exists?(id)
  end

  private

    def model_nesting
      resource_class.const_defined?(:NESTED_SCOPES) ? resource_class::NESTED_SCOPES.first : :none
    end

    # Helper methods
    def resource_class
      self.class.name.sub('Test', '').singularize.constantize
    end
end
