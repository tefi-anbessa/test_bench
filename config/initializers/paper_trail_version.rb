# Can't reopen PaperTrail::Version from app/models/paper_trail/version.rb -
# Zeitwerk would treat that path as the autoload target for the constant
# and load it before the gem's own file defines the real ActiveRecord
# class, breaking `belongs_to`. paper_trail's own Railtie defines the class
# inside this same on_load(:active_record) hook - registering ours here
# (this initializer always runs after gem railties) guarantees it runs
# after paper_trail's, once the class genuinely exists.
ActiveSupport.on_load(:active_record) do
  # whodunnit is a bare bigint user id (not the gem's default string) -
  # resolves it to a User without an N+1 per row in the versions partial.
  PaperTrail::Version.belongs_to :whodunnit_user, class_name: "User", foreign_key: :whodunnit, optional: true
end
