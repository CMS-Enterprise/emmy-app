# frozen_string_literal: true

module Personas
  # Mode 1 (hub_data_preloaded): gives a new flow its persona's payroll
  # accounts as if each had already connected and finished syncing, so the
  # tester lands on a Hub that shows the persona's jobs.
  #
  # Mirrors Webhooks::Argyle::EventsController#process_webhook_event: the same
  # webhook events, the same ArgyleReport (answered from the persona by
  # ArgyleServiceResolver), the same success rule and the same
  # flow.after_payroll_sync_succeeded hook that persists the summaries. If that
  # rule changes, change it here too. It sends none of the sync analytics
  # events, so seeded data is never counted as a real sync.
  module HubSeeder
    MODE = "hub_data_preloaded"
    SYNC_EVENTS = %w[accounts.connected identities.added paystubs.fully_synced gigs.fully_synced users.fully_synced].freeze

    # Returns the accounts it created, or [] when it did nothing.
    def self.seed(flow)
      return [] unless flow.test_persona_mode == MODE
      return [] if flow.payroll_accounts.exists?

      persona = flow.test_persona
      argyle_service = ArgyleServiceResolver.for(flow)
      account_ids = Renderers::Argyle.new(persona: persona, range: Date.current..Date.current).account_ids

      # A savepoint, so a failure rolls back the seeding even inside a
      # caller's transaction (the override confirmation's invitation lock).
      ActiveRecord::Base.transaction(requires_new: true) do
        account_ids.map { |account_id| seed_account(flow, account_id, argyle_service) }
      end
    rescue => ex
      raise unless Rails.env.production?

      NewRelic::Agent.notice_error(ex)
      Rails.logger.error "Unable to seed test persona #{persona&.key} for flow #{flow.id}: #{ex.message}"
      []
    end

    def self.seed_account(flow, account_id, argyle_service)
      payroll_account = PayrollAccount::Argyle.create!(
        flow: flow,
        aggregator_account_id: account_id,
        supported_jobs: Aggregators::Webhooks::Argyle.get_supported_jobs,
        synchronization_status: :in_progress,
        draft: false
      )
      SYNC_EVENTS.each do |event_name|
        payroll_account.webhook_events.create!(
          event_name: event_name,
          event_outcome: Aggregators::Webhooks::Argyle.get_webhook_event_outcome(event_name)
        )
      end

      lookback_days = flow.aggregator_lookback_days ||
        Rails.application.config.client_agencies[flow.cbv_applicant.client_agency_id].pay_income_days
      report = Aggregators::AggregatorReports::ArgyleReport.new(
        payroll_accounts: [ payroll_account ],
        argyle_service: argyle_service,
        days_to_fetch_for_w2: lookback_days[:w2],
        days_to_fetch_for_gig: lookback_days[:gig],
        reporting_date_range: flow.reporting_window_range
      )
      report.fetch

      if payroll_account.necessary_jobs_succeeded? && report.valid?(:useful_report)
        payroll_account.update!(synchronization_status: :succeeded)
        flow.after_payroll_sync_succeeded(payroll_account, report)
      else
        payroll_account.update!(synchronization_status: :failed)
      end

      payroll_account
    end
    private_class_method :seed_account
  end
end
