# Shared behavior for any model with an `ingress_protection` column -
# stores just the two IEC 60529 digits ("44"), never the "IP" prefix,
# which #ip_rating adds back for display. Valid digit ranges come from
# Constants.ingress_protection itself, not hardcoded, so this stays
# correct if that list ever changes.
module IngressProtected
  extend ActiveSupport::Concern

  FIRST_DIGITS = Constants.ingress_protection.first_digit.to_h.values.map(&:to_s)
  SECOND_DIGITS = Constants.ingress_protection.second_digit.to_h.values.map(&:to_s)
  FORMAT = /\A[#{FIRST_DIGITS.join}][#{SECOND_DIGITS.join}]\z/

  included do
    validates :ingress_protection, format: { with: FORMAT }, allow_blank: true
  end

  # "IP44" - the stored digits with their display prefix, or nil if unset.
  def ip_rating
    return nil if ingress_protection.blank?
    "#{I18n.t('ingress_protection.ip')}#{ingress_protection}"
  end

  # The two IEC 60529 digit meanings joined into one sentence, or nil if
  # unset - built from the two digits individually, not the
  # engineering.yml `standard_ratings` list (which only precomputes 14
  # of the 70 possible combinations).
  def ip_rating_description
    return nil if ingress_protection.blank?
    first_key = Constants.ingress_protection.first_digit.to_h.key(ingress_protection[0].to_i)
    second_key = Constants.ingress_protection.second_digit.to_h.key(ingress_protection[1].to_i)
    [I18n.t("ingress_protection.first_digit.#{first_key}"),
     I18n.t("ingress_protection.second_digit.#{second_key}")].join(", ")
  end
end
