# frozen_string_literal: true

module Personas
  # The single source of truth for test personas. Launcher summaries, the LA
  # catalog page and generated aggregator data all come from these entries.
  #
  # Why persona numbers keep a margin from the thresholds
  #
  # A month meets the requirement with at least 80 hours or at least $580.
  # But a persona's monthly total is not fixed. It depends on how many pay
  # dates fall in each calendar month:
  #
  # - weekly pay gives 4 paychecks in some months and 5 in others
  # - biweekly pay gives 2 in most months and 3 in a couple
  # - the reporting window is relative to the date the flow runs, so the same
  #   persona lands differently depending on the day you test it
  #
  # A persona tuned to exactly 80 hours would meet in some months and miss in
  # others, or flip depending on the day. "MultiEmployer meets" would only be
  # true some of the time, which is no use in a demo or an end-to-end test.
  #
  # So each persona's numbers are set from its worst month, not its average:
  #
  # - "meets" personas clear at least 100 hours or at least $725 even in
  #   their leanest month (2 biweekly or 4 weekly paychecks)
  # - "does not meet" personas stay at or under 60 hours and $435 even in
  #   their richest month (3 biweekly or 5 weekly paychecks)
  #
  # Those lines sit 25% beyond the thresholds. The pay-date swing is already
  # covered by using the worst month; the 25% is extra room, so a small change
  # to a persona's numbers, to the renderer or to the thresholds doesn't
  # quietly flip an outcome, and the result is obvious at a glance.
  #
  # spec/lib/personas/renderers/argyle_spec.rb checks every full month of a
  # 6-month window for every persona, through the real ArgyleReport.
  #
  # The cost is that no persona sits exactly on the line. Exact-boundary
  # behaviour (exactly 80 hours, exactly $580) belongs in unit specs on the
  # progress calculator, where the numbers are fixed. A boundary persona would
  # need a monthly or fixed schedule so that its total doesn't move.
  #
  # LA scenario 2 (quarterly pay) is left out until LA says how quarterly pay
  # should read against the monthly rule.
  module Catalog
    PERSONAS = [
      Persona.new(
        key: :w2_daily,
        trigger_first_name: "W2Daily",
        la_scenario: 1,
        employers: [
          Employer.new(name: "Sunrise Staffing", kind: :w2, frequency: :daily,
                       compensation: :hourly, rate_cents: 18_00, hours_per_period: 4)
        ],
        expected_outcomes: { activity: :meets }
      ),
      Persona.new(
        key: :multi_employer,
        trigger_first_name: "MultiEmployer",
        la_scenario: 3,
        employers: [
          Employer.new(name: "Harbor Freight Logistics", kind: :w2, frequency: :biweekly,
                       compensation: :hourly, rate_cents: 16_00, hours_per_period: 35),
          Employer.new(name: "Bayou Bookkeeping", kind: :w2, frequency: :monthly,
                       compensation: :salaried, rate_cents: 800_00, hours_per_period: 35)
        ],
        expected_outcomes: { activity: :meets }
      ),
      Persona.new(
        key: :w2_weekly,
        trigger_first_name: "W2Weekly",
        la_scenario: 4,
        employers: [
          Employer.new(name: "Riverbend Grocery", kind: :w2, frequency: :weekly,
                       compensation: :hourly, rate_cents: 17_00, hours_per_period: 25)
        ],
        expected_outcomes: { activity: :meets }
      ),
      Persona.new(
        key: :w2_plus_gig,
        trigger_first_name: "W2PlusGig",
        la_scenario: 5,
        employers: [
          Employer.new(name: "Bullseye Retail", kind: :w2, frequency: :biweekly,
                       compensation: :hourly, rate_cents: 15_50, hours_per_period: 32),
          Employer.new(name: "Zoom Rides", kind: :gig, frequency: :weekly,
                       compensation: :per_trip, rate_cents: 12_00, hours_per_period: 6,
                       gig_trips_per_period: 15, gig_miles_per_trip: 8)
        ],
        expected_outcomes: { activity: :meets }
      ),
      Persona.new(
        key: :hourly,
        trigger_first_name: "Hourly",
        la_scenario: 6,
        employers: [
          Employer.new(name: "Magnolia Home Care", kind: :w2, frequency: :semimonthly,
                       compensation: :hourly, rate_cents: 16_00, hours_per_period: 55)
        ],
        expected_outcomes: { activity: :meets }
      ),
      Persona.new(
        key: :low_hours_and_income,
        trigger_first_name: "LowHoursAndIncome",
        la_scenario: 7,
        employers: [
          Employer.new(name: "Corner Books", kind: :w2, frequency: :weekly,
                       compensation: :hourly, rate_cents: 11_00, hours_per_period: 7)
        ],
        expected_outcomes: { activity: :does_not_meet }
      ),
      Persona.new(
        key: :low_hours,
        trigger_first_name: "LowHours",
        la_scenario: 7,
        employers: [
          Employer.new(name: "Pelican Legal Services", kind: :w2, frequency: :biweekly,
                       compensation: :hourly, rate_cents: 35_00, hours_per_period: 18)
        ],
        expected_outcomes: { activity: :meets }
      ),
      Persona.new(
        key: :low_income,
        trigger_first_name: "LowIncome",
        la_scenario: 7,
        # A tipped server: $2.13/hr base wage, tips not on the paystub.
        employers: [
          Employer.new(name: "Crescent City Diner", kind: :w2, frequency: :weekly,
                       compensation: :hourly, rate_cents: 2_13, hours_per_period: 30)
        ],
        expected_outcomes: { activity: :meets }
      )
    ].freeze

    def self.all
      PERSONAS
    end

    def self.find(key)
      PERSONAS.find { |persona| persona.key == key&.to_sym }
    end

    def self.find_by_trigger(first_name)
      return nil if first_name.blank?

      PERSONAS.find { |persona| persona.trigger_first_name.casecmp?(first_name.strip) }
    end
  end
end
