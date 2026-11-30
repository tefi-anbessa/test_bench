# frozen_string_literal: true

module Locale
  # Base locales only - excludes region variants (e.g. en-AU), which rely
  # on I18n's own fallback chain rather than carrying their own
  # translation files. See config/locales/INTERNATIONALIZATION.md.
  def self.full_locales
    I18n.available_locales.reject { |locale| locale.to_s.include?("-") }
  end
end
