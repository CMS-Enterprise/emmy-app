require "rails_helper"

RSpec.describe Personas::PaySchedule do
  let(:half_year) { Date.new(2026, 1, 1)..Date.new(2026, 6, 30) }

  def pay_dates(frequency, range)
    described_class.pay_periods(frequency: frequency, range: range).map(&:end)
  end

  it "pays daily on every day of the range" do
    expect(pay_dates(:daily, half_year).size).to eq(181)
  end

  it "pays weekly, walking back from the end of the range" do
    dates = pay_dates(:weekly, half_year)

    expect(dates.size).to eq(26)
    expect(dates.last).to eq(Date.new(2026, 6, 30))
    expect(dates.first).to eq(Date.new(2026, 1, 6))
  end

  it "gives weekly periods seven days long, ending on the pay date" do
    period = described_class.pay_periods(frequency: :weekly, range: half_year).last

    expect(period).to eq(Date.new(2026, 6, 24)..Date.new(2026, 6, 30))
  end

  it "pays biweekly, walking back from the end of the range" do
    dates = pay_dates(:biweekly, half_year)

    expect(dates.size).to eq(13)
    expect(dates.first).to eq(Date.new(2026, 1, 13))
  end

  it "pays semi-monthly on the 15th and the last day of each month, including February" do
    dates = pay_dates(:semimonthly, half_year)

    expect(dates.size).to eq(12)
    expect(dates).to include(Date.new(2026, 2, 15), Date.new(2026, 2, 28))
    expect(dates.group_by(&:month).values.map(&:size)).to all(eq(2))
  end

  it "gives semi-monthly periods from the 1st to the 15th and from the 16th to the month end" do
    periods = described_class.pay_periods(frequency: :semimonthly, range: Date.new(2026, 2, 1)..Date.new(2026, 2, 28))

    expect(periods).to eq([
      Date.new(2026, 2, 1)..Date.new(2026, 2, 15),
      Date.new(2026, 2, 16)..Date.new(2026, 2, 28)
    ])
  end

  it "pays monthly on each month end" do
    expect(pay_dates(:monthly, half_year)).to eq([
      Date.new(2026, 1, 31), Date.new(2026, 2, 28), Date.new(2026, 3, 31),
      Date.new(2026, 4, 30), Date.new(2026, 5, 31), Date.new(2026, 6, 30)
    ])
  end

  it "pays quarterly on calendar quarter ends" do
    expect(pay_dates(:quarterly, half_year)).to eq([ Date.new(2026, 3, 31), Date.new(2026, 6, 30) ])
  end

  it "has no quarterly pay date in a one-month range that misses a quarter end" do
    expect(pay_dates(:quarterly, Date.new(2026, 5, 1)..Date.new(2026, 5, 31))).to be_empty
  end

  it "skips pay dates that would fall outside a range ending mid-month" do
    dates = pay_dates(:semimonthly, Date.new(2026, 1, 1)..Date.new(2026, 2, 20))

    expect(dates).to eq([ Date.new(2026, 1, 15), Date.new(2026, 1, 31), Date.new(2026, 2, 15) ])
  end

  it "rejects an unknown frequency" do
    expect { described_class.pay_periods(frequency: :fortnightly, range: half_year) }
      .to raise_error(ArgumentError, /fortnightly/)
  end
end
