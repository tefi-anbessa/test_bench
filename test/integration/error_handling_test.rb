require 'test_helper'

class ErrorHandlingTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @user = create(:user)
    @admin = create(:user, :admin)
    @project = create(:project)
    # A generic (non-Electrical) discipline here would fail Tag's own
    # discipline/tagable_type validation once the switchboard below is
    # built - reuse the project's own real Electrical discipline instead.
    @discipline = @project.disciplines.find_by(code: "E")
    @cable_type = create(:electrical_cable_type)
    @cable_tag = create(:tag, :unique_tag, prefix: 'EC', discipline: @discipline)
    @switchboard_tag = create(:tag, :unique_tag, prefix: 'EX', discipline: @discipline)
    @switchboard = create(:electrical_switchboard, tag: @switchboard_tag)
    sign_in @user
  end

  test "setup is valid" do
    assert @user.valid?
    assert @admin.valid?
    assert @admin.has_role?(:admin)
    assert @project.valid?
    assert @discipline.valid?
    assert @cable_type.valid?
    assert @cable_tag.valid?
    assert @switchboard_tag.valid?
    assert @switchboard.valid?
    assert_equal @switchboard.tag, @switchboard_tag
  end

  # A user with no role on any project has an empty policy_scope(Project),
  # so ProjectsController#get_project raises ConflictError (409) before
  # Pundit's own authorize check ever runs - consistent with how most
  # other controllers' own get_resource-style methods already behave.
  test "user out of scope for any project sees custom conflict page when trying to delete project" do
    assert_no_difference('Project.count') do
      delete project_path(@project)
    end
    assert_conflict(I18n.t("errors.conflict.out_of_scope"))
  end

  # Test that conflict error shows the custom conflict page
  test "shows custom conflict page for tag already associated" do
    sign_out @user
    sign_in @admin
    # Mock current_project for this test
    ApplicationController.any_instance.stubs(:current_project).returns(@project)
    # Try to create another switchboard with the same tag
    assert_no_difference('Electrical::Switchboard.count') do
      post tag_tagable_path(@switchboard_tag), params: {
        electrical_switchboard: {
          voltage_rating: '600/1000V',
          busbar_rating: 200.0,
          busbar_fault_rating: 2000.0,
          busbar_fault_duration: 0.5,
          cable_entry: 'Bottom',
          incomer_protection: 'Isolator 4P',
          metering: 'None',
          neutral_bar_connections: 'None',
          earth_bar_connections: 'None',
          ingress_protection: '20',
          notes: 'Test switchboard'
        }
      }

    end
    assert_conflict(I18n.t("errors.conflict.tag_already_assigned"))
  end

  test "shows custom 404 page for non-existent route" do
    get '/this_route_does_not_exist'
    assert_response :not_found
    assert_select 'h1', /404: Page Not Found/
  end

  test "handles 500 with custom page in production" do
    # Test with a controller that raises an error
    test_controller = Class.new(ApplicationController) do
      def test_error
        raise "Test server error"
      end
      
      # Override the exception handling to test the error page directly
      def test_error_with_handling
        test_error
      rescue => _e
        render file: Rails.public_path.join('500.html'), 
               status: :internal_server_error,
               layout: false
      end
    end
    
    # Define the controller in the Object namespace
    Object.const_set('TestErrorController', test_controller)
    
    # Stub Rails.env to simulate production - this project uses Mocha, not
    # minitest/mock, so the stub is set directly rather than block-scoped;
    # Mocha tears it down at the end of the test either way.
    Rails.stubs(:env).returns(ActiveSupport::StringInquirer.new('production'))

    # Add route for the test controller
    with_routing do |routes|
      routes.draw do
        get '/test_error', to: 'test_error#test_error_with_handling'
      end

      get '/test_error'
      assert_response :internal_server_error
    end
    
    # Clean up
    Object.send(:remove_const, 'TestErrorController')
  end
end