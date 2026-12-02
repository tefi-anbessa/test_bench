require "test_helper"

class UsersControllerTest < ActionController::TestCase
  include Devise::Test::ControllerHelpers

  setup do
    # UsersController always sets @swatch from the app_theme swatch (users
    # have no project/discipline of their own to theme from) - this must
    # exist for any view in this controller to render.
    create(:swatch, name: "app_theme")
    @user = create(:user)
    @admin = create(:user, :admin)
    @app_owner = create(:user, :app_owner)
  end

  test "should not get any action if not authenticated" do
    get :index
    assert_unauthenticated
  end

  # Index action tests
  test "should get index for signed in users" do
    sign_in @user
    get :index
    assert_response :success
  end

  # Show action tests
  test "should show own user profile to signed in users" do
    sign_in @user
    get :show, params: { id: @user.id }
    assert_response :success
  end

  # Edit action tests
  test "should get edit for own profile" do
    sign_in @user
    get :edit, params: { id: @user.id }
    assert_response :success
  end

  test "should not get edit for another user's profile" do
    sign_in @user
    get :edit, params: { id: @admin.id }
    assert_forbidden
  end

  test "admin should get edit for another user's profile" do
    sign_in @admin
    get :edit, params: { id: @user.id }
    assert_response :success
  end

  # Update action tests
  test "should update own profile fields" do
    sign_in @user
    patch :update, params: { id: @user.id, user: { job_title: "Design Engineer", time_zone: "UTC" } }
    assert_redirected_to user_path(@user)
    assert_equal "Design Engineer", @user.reload.job_title
  end

  test "should not update another user's profile" do
    @admin.update!(job_title: "Original title")
    sign_in @user
    patch :update, params: { id: @admin.id, user: { job_title: "Hacked" } }
    assert_forbidden
    assert_equal "Original title", @admin.reload.job_title
  end

  test "update sets the locale cookie when preferred_locale changes" do
    sign_in @user
    patch :update, params: { id: @user.id, user: { preferred_locale: "km" } }
    assert_equal "km", cookies[:locale]
  end

  test "update can attach an avatar" do
    sign_in @user
    avatar = fixture_file_upload(Rails.root.join("app/assets/images/HAL9000.jpg"), "image/jpeg")
    patch :update, params: { id: @user.id, user: { avatar: avatar } }
    assert @user.reload.avatar.attached?
  end

  # Version history action tests
  test "should show a past version of own profile" do
    sign_in @user
    version = nil
    with_versioning { @user.paper_trail.save_with_version; version = @user.versions.last }
    get :show_version, params: { id: @user.id, version_id: version.id }
    assert_response :success
  end

  # UserPolicy#show? (and so history?) doesn't check self vs other - any
  # signed in user can view any user's show page, unlike edit/update/restore.
  test "any signed in user can view another user's history, same as show?" do
    sign_in @user
    version = nil
    with_versioning { @admin.paper_trail.save_with_version; version = @admin.versions.last }
    get :show_version, params: { id: @admin.id, version_id: version.id }
    assert_response :success
  end

  # Restore action tests
  test "should restore own profile fields to a past version" do
    sign_in @user
    original_job_title = @user.job_title
    version = nil
    with_versioning do
      @user.paper_trail.save_with_version
      version = @user.versions.last
      @user.update!(job_title: "Changed title")
    end
    post :restore_version, params: { id: @user.id, version_id: version.id }
    assert_redirected_to user_path(@user)
    if original_job_title.nil?
      assert_nil @user.reload.job_title
    else
      assert_equal original_job_title, @user.reload.job_title
    end
  end

  test "should not restore another user's profile" do
    sign_in @user
    version = nil
    with_versioning { @admin.paper_trail.save_with_version; version = @admin.versions.last }
    post :restore_version, params: { id: @admin.id, version_id: version.id }
    assert_forbidden
  end

  # restorable_attributes is scoped to the same allowlist user_params
  # permits (see UsersController) - Devise security columns are in every
  # version's snapshot (has_paper_trail has no skip: on User), but must
  # never be written back by a restore.
  test "restore never overwrites Devise security columns, even though the snapshot contains the old values" do
    original_job_title = @user.job_title
    version = nil
    with_versioning do
      @user.paper_trail.save_with_version
      version = @user.versions.last
      @user.update!(job_title: "Changed title")
    end
    # Sign in only after changing the password hash directly - Devise
    # invalidates existing sessions on an encrypted_password change
    # (derives the session's authenticatable_salt from it), so doing this
    # the other way around would sign the test's own session back out.
    @user.update_column(:encrypted_password, "a_different_hash_simulating_a_password_change")
    sign_in @user
    post :restore_version, params: { id: @user.id, version_id: version.id }
    assert_redirected_to user_path(@user)
    @user.reload
    if original_job_title.nil?
      assert_nil @user.job_title
    else
      assert_equal original_job_title, @user.job_title
    end
    assert_equal "a_different_hash_simulating_a_password_change", @user.encrypted_password
  end
end
