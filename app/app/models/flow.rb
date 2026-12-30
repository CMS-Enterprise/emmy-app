class Flow < ApplicationRecord
  self.abstract_class = true

  has_many :payroll_accounts, as: :flow, dependent: :destroy

  VALID_VERIFICATION_RANGES = %w[last_complete_month last_12_complete_months].freeze

  def self.flow_attributes_from_params(params)
    {}
  end

  def has_account_with_required_data?
    payroll_accounts.any?(&:sync_succeeded?)
  end

  def fully_synced_payroll_accounts
    payroll_accounts.select { |account| account.has_fully_synced? }
  end

  def aggregator_lookback_days
    nil
  end

  # The Personas::Persona whose generated data stands in for this flow's
  # aggregator data, or nil. Only internal environments ever have one. This is
  # the one place that answers "does this flow have a persona?", so code that
  # serves persona data never reads the invitation itself.
  def test_persona
    return nil unless Rails.application.config.is_internal_environment

    Personas::Catalog.find(invitation_test_persona)
  end

  # "hub_data_preloaded" or "user_connects_payroll", or nil whenever
  # test_persona is nil.
  def test_persona_mode
    test_persona && invitation_test_persona_mode
  end

  def reporting_window_display
    nil
  end

  def reporting_window_range
    nil
  end

  def after_payroll_sync_succeeded(_payroll_account, _report)
    nil
  end

  def activity_month_order_oldest_first?
    false
  end

  def set_required_month_count!(_requested_count)
    nil
  end

  def set_reporting_window_months!(_requested_months)
    nil
  end

  def shift_reporting_window_start!(_date_str)
    nil
  end

  private

  # The persona key stored on this flow's invitation. Flow types that can carry
  # a persona override this.
  def invitation_test_persona
    nil
  end

  def invitation_test_persona_mode
    nil
  end
end
