# frozen_string_literal: true

module Personas
  # Turns a pay frequency and a date range into pay periods. Each period ends
  # on its pay date, and every pay date falls inside the range, so the same
  # range always gives the same periods.
  #
  # Daily, weekly and biweekly pay walk back from the end of the range.
  # Semi-monthly, monthly and quarterly pay follow the calendar.
  module PaySchedule
    STEP_DAYS = { daily: 1, weekly: 7, biweekly: 14 }.freeze

    def self.pay_periods(frequency:, range:)
      case frequency.to_sym
      when :daily, :weekly, :biweekly then fixed_length_periods(STEP_DAYS.fetch(frequency.to_sym), range)
      when :semimonthly then semimonthly_periods(range)
      when :monthly then calendar_periods(range, months: 1)
      when :quarterly then calendar_periods(range, months: 3)
      else raise ArgumentError, "unknown pay frequency #{frequency.inspect}"
      end
    end

    def self.fixed_length_periods(step, range)
      pay_dates = range.end.step(range.begin, -step).to_a.reverse
      pay_dates.map { |pay_date| (pay_date - (step - 1))..pay_date }
    end

    def self.semimonthly_periods(range)
      months_in(range).flat_map do |month|
        [
          month..(month + 14),
          (month + 15)..month.end_of_month
        ]
      end.select { |period| range.cover?(period.end) }
    end

    def self.calendar_periods(range, months:)
      months_in(range)
        .map { |month| month.beginning_of_month.advance(months: -(months - 1))..month.end_of_month }
        .select { |period| period.end.month % months == 0 && range.cover?(period.end) }
    end

    def self.months_in(range)
      (range.begin.beginning_of_month..range.end).select { |day| day.day == 1 }
    end

    private_class_method :fixed_length_periods, :semimonthly_periods, :calendar_periods, :months_in
  end
end
