require "test_helper"

class UserTest < ActiveSupport::TestCase
  def setup
    @user = build(:user)
  end

  test "should be valid" do
    assert @user.valid?
  end

  test "label and long_label are the name" do
    assert_equal @user.name, @user.label
    assert_equal @user.name, @user.long_label
  end

  test "name should be present" do
    @user.name = ""
    assert_not @user.valid?
    assert_includes @user.errors[:name], I18n.t("errors.messages.blank")
  end

  test "email should be present" do
    @user.email = "     "
    assert_not @user.valid?
  end

  test "name should not be too long" do
    @user.name = "a" * 51
    assert_not @user.valid?
  end

  test "email should not be too long" do
    @user.email = "a" * 244 + "@example.com"
    assert_not @user.valid?
  end

  test "email validation should accept valid addresses" do
    valid_addresses = %w[user@example.com USER@foo.COM A_US-ER@foo.bar.org
                         first.last@foo.jp alice+bob@baz.cn]
    valid_addresses.each do |valid_address|
      @user.email = valid_address
      assert @user.valid?, "#{valid_address.inspect} should be valid"
    end
  end

  test "email addresses should be unique" do
    duplicate_user = @user.dup
    duplicate_user.email = @user.email.upcase
    @user.save
    assert_not duplicate_user.valid?
  end

  test "email addresses should be saved as lowercase" do
    mixed_case_email = "Foo@ExAMPle.CoM"
    @user.email = mixed_case_email
    @user.save
    assert_equal mixed_case_email.downcase, @user.reload.email
  end

  test "password should be present (nonblank)" do
    @user.password = @user.password_confirmation = " " * 6
    assert_not @user.valid?
  end

  test "password should have a minimum length" do
    @user.password = @user.password_confirmation = "a" * 5
    assert_not @user.valid?
  end

  test "usernames should be unique (case-insensitive)" do
    duplicate_user = @user.dup
    duplicate_user.email = "different@example.com"
    duplicate_user.name = @user.name.upcase
    @user.save
    assert_not duplicate_user.valid?, "Username should be unique (case-insensitive)"
    assert_includes duplicate_user.errors[:name], 'has already been taken'
  end

  test "time_zone defaults to UTC and must be a real zone" do
    assert_equal "UTC", @user.time_zone
    @user.time_zone = "Not A Real Zone"
    assert_not @user.valid?
    @user.time_zone = "Melbourne"
    assert @user.valid?
  end

  test "time_zone cannot be blank" do
    @user.time_zone = ""
    assert_not @user.valid?
  end

  test "preferred_locale must be an available locale, but may be blank" do
    @user.preferred_locale = nil
    assert @user.valid?
    @user.preferred_locale = "km"
    assert @user.valid?
    @user.preferred_locale = "fr"
    assert_not @user.valid?
  end

  test "job_title is optional but length limited" do
    @user.job_title = nil
    assert @user.valid?
    @user.job_title = "a" * 101
    assert_not @user.valid?
  end

  test "initials are the first two characters of the name, upcased" do
    @user.name = "alice"
    assert_equal "AL", @user.initials
  end
end
