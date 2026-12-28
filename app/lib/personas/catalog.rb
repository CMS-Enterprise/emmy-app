# frozen_string_literal: true

module Personas
  # The single source of truth for test personas. Launcher summaries, the LA
  # catalog page and generated aggregator data all come from these entries.
  #
  # Numbers are chosen so every full calendar month lands at least 25% away
  # from Emmy's activity thresholds (80 hours or $580 a month), whatever the
  # pay-date alignment. spec/lib/personas/renderers/argyle_spec.rb checks
  # this through the real ArgyleReport.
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
