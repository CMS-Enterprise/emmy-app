# frozen_string_literal: true

module Personas
  module Renderers
    # Renders a persona as Argyle API responses for one date range: the same
    # hash shapes Aggregators::Sdk::ArgyleService#fetch_*_api return. Each
    # persona employer is one Argyle account.
    #
    # Keys follow the recorded fixtures in spec/support/fixtures/argyle/
    # (sarah for W-2, bob for gig). IDs are UUIDv5s derived from the persona,
    # so the same persona and range always give the same output.
    class Argyle
      PERIODS_PER_YEAR = { daily: 365, weekly: 52, biweekly: 26, semimonthly: 24, monthly: 12, quarterly: 4 }.freeze
      ID_NAMESPACE = "6f1d3a4e-2b7c-5e8f-9a0b-1c2d3e4f5a6b" # fixed, arbitrary
      HIRE_DATE = "2022-01-03"
      TIMESTAMP = "2026-01-01T00:00:00Z"
      EMPLOYER_ADDRESS = {
        "city" => "Baton Rouge", "state" => "LA", "country" => "US",
        "postal_code" => "70802", "line1" => "100 Test Persona Way", "line2" => nil
      }.freeze

      ACCOUNT_ID_PREFIX = "persona-"

      # Whether an Argyle account ID is one of ours. Real Argyle IDs are UUIDs,
      # so they never start with the prefix.
      def self.persona_account_id?(account_id)
        account_id.to_s.start_with?(ACCOUNT_ID_PREFIX)
      end

      def initialize(persona:, range:)
        @persona = persona
        @range = range
      end

      def account_ids
        @persona.employers.each_index.map { |index| "#{ACCOUNT_ID_PREFIX}#{@persona.key}-#{index}" }
      end

      def identities(account:)
        employer = employer_for(account)

        {
          "results" => [ {
            "id" => uuid(account, "identity"),
            "account" => account,
            "address" => { "city" => "Baton Rouge", "line1" => "1 Example Street", "line2" => nil,
                           "state" => "LA", "country" => "US", "postal_code" => "70801" },
            "first_name" => @persona.trigger_first_name,
            "last_name" => @persona.last_name,
            "full_name" => "#{@persona.trigger_first_name} #{@persona.last_name}",
            "birth_date" => "1990-01-01",
            "email" => "#{@persona.key}@example.com",
            "phone_number" => "+15555550100",
            "picture_url" => nil,
            "employment_status" => "active",
            "employment_type" => employer.gig? ? "contractor" : "full-time",
            "job_title" => nil,
            "ssn" => "000-00-0000",
            "marital_status" => nil,
            "gender" => nil,
            "hire_date" => HIRE_DATE,
            "original_hire_date" => HIRE_DATE,
            "termination_date" => nil,
            "termination_reason" => nil,
            "employer" => employer.name,
            "base_pay" => base_pay(employer),
            "pay_cycle" => employer.frequency.to_s,
            "platform_ids" => { "employee_id" => nil, "position_id" => nil, "platform_user_id" => nil },
            "created_at" => TIMESTAMP,
            "updated_at" => TIMESTAMP,
            "metadata" => {},
            "employment" => employment_id(account)
          } ],
          "next" => nil,
          "previous" => nil
        }
      end

      def account(account:)
        employer = employer_for(account)

        {
          "id" => account,
          "user" => uuid("user"),
          "employers" => [ employer.name ],
          "item" => "item_persona_#{@persona.key}_#{account_index(account)}",
          "source" => "persona",
          "created_at" => TIMESTAMP,
          "updated_at" => TIMESTAMP,
          "scanned_at" => TIMESTAMP,
          "connection" => { "status" => "connected", "error_code" => nil, "error_message" => nil, "updated_at" => TIMESTAMP },
          "ongoing_refresh" => { "status" => "enabled" }
        }
      end

      def paystubs(account:)
        employer = employer_for(account)
        periods = PaySchedule.pay_periods(frequency: employer.frequency, range: @range)

        results = periods.each_with_index.map do |period, index|
          employer.gig? ? gig_paystub(account, employer, period) : w2_paystub(account, employer, period, index + 1)
        end

        { "results" => results, "next" => nil }
      end

      def gigs(account:)
        employer = employer_for(account)
        return { "results" => [], "next" => nil } unless employer.gig?

        periods = PaySchedule.pay_periods(frequency: employer.frequency, range: @range)
        results = periods.flat_map { |period| trips_in(account, employer, period) }

        { "results" => results, "next" => nil }
      end

      private

      def employer_for(account)
        @persona.employers.fetch(account_index(account))
      end

      def account_index(account)
        account_ids.index(account) || raise(KeyError, "#{@persona.key} has no Argyle account #{account.inspect}")
      end

      def employment_id(account)
        uuid(account, "employment")
      end

      def uuid(*parts)
        Digest::UUID.uuid_v5(ID_NAMESPACE, [ @persona.key, *parts ].join("/"))
      end

      def money(cents)
        format("%.2f", cents / 100.0)
      end

      def base_pay(employer)
        case employer.compensation
        when :hourly
          { "amount" => money(employer.rate_cents), "period" => "hourly", "currency" => "USD" }
        when :salaried
          annual = employer.rate_cents * PERIODS_PER_YEAR.fetch(employer.frequency)
          { "amount" => money(annual), "period" => "annual", "currency" => "USD" }
        else
          { "amount" => nil, "period" => nil, "currency" => nil }
        end
      end

      def w2_paystub(account, employer, period, count_so_far)
        gross = employer.gross_cents_per_period
        hours = format("%.2f", employer.hours_per_period)

        paystub_common(account, employer, period).merge(
          "paystub_period" => { "start_date" => datetime(period.begin), "end_date" => datetime(period.end) },
          "gross_pay" => money(gross),
          "net_pay" => money(gross),
          "hours" => hours,
          "gross_pay_ytd" => money(gross * count_so_far),
          "net_pay_ytd" => money(gross * count_so_far),
          "employer_address" => EMPLOYER_ADDRESS,
          "gross_pay_list" => [ {
            "name" => "Regular",
            "type" => "base",
            "start_date" => period.begin.iso8601,
            "end_date" => period.end.iso8601,
            "rate" => employer.compensation == :hourly ? money(employer.rate_cents) : nil,
            "hours" => hours,
            "amount" => money(gross),
            "hours_ytd" => nil,
            "amount_ytd" => nil
          } ]
        )
      end

      # Gig paystubs carry pay but no hours; hours come from the gigs
      # themselves, as in the recorded bob fixtures.
      def gig_paystub(account, employer, period)
        gross = employer.gross_cents_per_period

        paystub_common(account, employer, period).merge(
          "paystub_period" => { "start_date" => datetime(period.begin), "end_date" => datetime(period.end) },
          "gross_pay" => money(gross),
          "net_pay" => money(gross),
          "hours" => nil,
          "gross_pay_ytd" => nil,
          "net_pay_ytd" => nil,
          "employer_address" => nil,
          "gross_pay_list" => []
        )
      end

      def paystub_common(account, employer, period)
        {
          "id" => uuid(account, "paystub", period.end.iso8601),
          "account" => account,
          "payroll_document" => nil,
          "deduction_list" => [],
          "filing_status" => [],
          "tax_list" => [],
          "status" => "completed",
          "paystub_date" => datetime(period.end),
          "currency" => "USD",
          "deductions" => nil,
          "taxes" => nil,
          "reimbursements" => nil,
          "fees" => nil,
          "metadata" => {},
          "employer" => employer.name,
          "created_at" => TIMESTAMP,
          "updated_at" => TIMESTAMP,
          "destinations" => [],
          "gross_pay_list_totals" => nil,
          "employment" => employment_id(account)
        }
      end

      # Spreads the period's trips across its days inside the range, one hour
      # apart from 10:00 UTC, each the same length and pay.
      def trips_in(account, employer, period)
        days = period.select { |day| @range.cover?(day) }
        trips = employer.gig_trips_per_period
        seconds_per_trip = (employer.hours_per_period * 3600) / trips

        trips.times.map do |index|
          started_at = days[index % days.size].to_time(:utc) + (10 + index / days.size).hours
          ended_at = started_at + seconds_per_trip

          {
            "id" => uuid(account, "gig", started_at.iso8601),
            "account" => account,
            "employer" => employer.name,
            "created_at" => TIMESTAMP,
            "updated_at" => TIMESTAMP,
            "status" => "completed",
            "type" => "rideshare",
            "task_count" => 1,
            "start_datetime" => started_at.iso8601,
            "end_datetime" => ended_at.iso8601,
            "duration" => seconds_per_trip,
            "timezone" => "America/Chicago",
            "earning_type" => "work",
            "start_location" => nil,
            "end_location" => nil,
            "distance" => format("%.2f", employer.gig_miles_per_trip),
            "distance_unit" => "miles",
            "metadata" => {},
            "income" => {
              "currency" => "USD", "total_charge" => nil, "fees" => "0.00",
              "total" => money(employer.rate_cents), "pay" => money(employer.rate_cents),
              "tips" => "0.00", "bonus" => "0.00", "other" => "0.00", "customer_price" => nil
            },
            "income_rates" => { "hour" => nil, "mile" => nil },
            # Argyle intends gigs to carry the employment that also holds the
            # account's paystubs; our recorded gig fixtures predate that.
            "employment" => employment_id(account)
          }
        end
      end

      def datetime(date)
        "#{date.iso8601}T00:00:00Z"
      end
    end
  end
end
