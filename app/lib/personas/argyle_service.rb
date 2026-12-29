# frozen_string_literal: true

module Personas
  # Stands in for Aggregators::Sdk::ArgyleService when a flow has a test
  # persona. The fetch methods ArgyleReport uses answer from
  # Personas::Renderers::Argyle for the persona's accounts, so the report,
  # its calculations and transmission run unchanged on persona data. Deleting
  # a persona account does nothing, since it never existed at Argyle.
  #
  # Everything else (creating users and tokens, the webhook secret, accounts
  # the persona doesn't have) goes to the real service, so the Argyle modal
  # and its webhooks keep working in user_connects_payroll mode.
  #
  # ArgyleServiceResolver builds it for flows; the stub_persona spec helper
  # uses it to render HTTP responses.
  class ArgyleService < SimpleDelegator
    def initialize(persona:, real_service:)
      super(real_service)
      @persona = persona
      @account_ids = Renderers::Argyle.new(persona: persona, range: Date.current..Date.current).account_ids
    end

    def fetch_identities_api(account: nil, **params)
      return super unless persona_account?(account)

      renderer.identities(account: account)
    end

    def fetch_account_api(account: nil)
      return super unless persona_account?(account)

      renderer.account(account: account)
    end

    def fetch_paystubs_api(account: nil, from_start_date: nil, to_start_date: nil, **params)
      return super unless persona_account?(account)

      renderer(from_start_date, to_start_date).paystubs(account: account)
    end

    def fetch_gigs_api(account: nil, from_start_datetime: nil, to_start_datetime: nil, **params)
      return super unless persona_account?(account)

      renderer(from_start_datetime, to_start_datetime).gigs(account: account)
    end

    def delete_account_api(account:)
      return super unless persona_account?(account)

      nil
    end

    private

    def persona_account?(account)
      @account_ids.include?(account)
    end

    # Identities and accounts don't depend on dates, so they use any range.
    # A missing date means today.
    def renderer(from = nil, to = nil)
      Renderers::Argyle.new(persona: @persona, range: (from || Date.current).to_date..(to || Date.current).to_date)
    end
  end
end
