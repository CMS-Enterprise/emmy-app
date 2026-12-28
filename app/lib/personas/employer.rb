# frozen_string_literal: true

module Personas
  # One job a persona holds. Aggregator-neutral: renderers turn it into
  # Argyle (or, later, Pinwheel) responses.
  #
  # rate_cents means:
  #   compensation :hourly   -> pay per hour
  #   compensation :salaried -> pay per pay period
  #   compensation :per_trip -> pay per gig trip (kind :gig)
  Employer = Data.define(
    :name,
    :kind,
    :frequency,
    :compensation,
    :rate_cents,
    :hours_per_period,
    :gig_trips_per_period,
    :gig_miles_per_trip
  ) do
    def initialize(gig_trips_per_period: nil, gig_miles_per_trip: nil, **attributes)
      super
    end

    def gig?
      kind == :gig
    end

    def gross_cents_per_period
      case compensation
      when :hourly then rate_cents * hours_per_period
      when :salaried then rate_cents
      when :per_trip then rate_cents * gig_trips_per_period
      else raise ArgumentError, "unknown compensation #{compensation.inspect}"
      end
    end

    def miles_per_period
      return 0 unless gig?

      gig_trips_per_period * gig_miles_per_trip
    end

    def summary
      parts = [
        gig? ? "#{name} (gig)" : name,
        frequency.to_s,
        "~$#{(gross_cents_per_period / 100.0).round} per pay",
        "~#{hours_per_period} hrs per pay"
      ]
      parts << "~#{miles_per_period} miles per pay" if gig?
      parts.join(" · ")
    end
  end
end
