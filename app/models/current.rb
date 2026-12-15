# frozen_string_literal: true

# Request-scoped "who's doing this", for model-level code that has no
# other way to reach the signed-in user - e.g. CompletesParentTransition's
# after_create callback, which runs inside ActiveRecord's own save and
# has no controller in scope at all. Set once per request
# (ApplicationController's own before_action) and reset automatically
# after each request by Rails' executor, same lifecycle as any other
# ActiveSupport::CurrentAttributes class.
class Current < ActiveSupport::CurrentAttributes
  attribute :user
end
