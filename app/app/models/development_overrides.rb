# Undocumented API support for internal testing. Never honored outside internal environments.
class DevelopmentOverrides
  include ActiveModel::Model

  FIELDS = %w[reporting_window reporting_window_months reporting_window_start renewal_required_months session_timeout_minutes expire_immediately].freeze
  attr_accessor(*FIELDS)

  validates :reporting_window, inclusion: { in: %w[application renewal] }, allow_nil: true
  validates :reporting_window_months, :renewal_required_months,
    numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 12 }, allow_nil: true
  validates :session_timeout_minutes,
    numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 120 }, allow_nil: true
  validates :expire_immediately, inclusion: { in: [ true, false, "true", "false" ] }, allow_nil: true
  validate :valid_start_date
  validate :required_months_fit_window

  def self.for(invitation)
    new(Rails.application.config.is_internal_environment ? invitation&.development_overrides.to_h : {})
  end

  def to_h
    FIELDS.index_with { |field| public_send(field) }.compact_blank
  end

  def expire_immediately?
    [ true, "true" ].include?(expire_immediately)
  end

  def activity_attributes(invitation)
    attributes = {}
    attributes[:reporting_window_type] = reporting_window if reporting_window
    months = reporting_window_months&.to_i
    if reporting_window && !months
      months = if reporting_window == "renewal"
                 ActivityFlow::DEFAULT_RENEWAL_REPORTING_WINDOW_MONTHS
               else
                 Rails.application.config.client_agencies[invitation.client_agency_id].application_reporting_months || ActivityFlow::DEFAULT_APPLICATION_REPORTING_WINDOW_MONTHS
               end
    end
    attributes[:reporting_window_months] = months if months
    attributes[:renewal_required_months] = renewal_required_months.to_i if renewal_required_months
    if reporting_window_start
      months ||= case invitation.verification_range
                 when "last_complete_month" then 1
                 when "last_12_complete_months" then 12
                 else Rails.application.config.client_agencies[invitation.client_agency_id].application_reporting_months || ActivityFlow::DEFAULT_APPLICATION_REPORTING_WINDOW_MONTHS
                 end
      attributes[:created_at] = (Date.iso8601(reporting_window_start).beginning_of_month + months.months).beginning_of_day
    end
    attributes
  end

  private

  def valid_start_date
    return if reporting_window_start.nil?

    Date.iso8601(reporting_window_start)
  rescue Date::Error, TypeError
    errors.add(:reporting_window_start, :invalid)
  end

  def required_months_fit_window
    window_months = reporting_window_months || (6 if reporting_window == "renewal")
    return unless window_months && renewal_required_months
    return if errors[:reporting_window_months].any? || errors[:renewal_required_months].any?
    return if renewal_required_months.to_i <= window_months.to_i

    errors.add(:renewal_required_months, :less_than_or_equal_to, count: window_months)
  end
end
