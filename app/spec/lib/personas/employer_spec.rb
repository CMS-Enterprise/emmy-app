require "rails_helper"

RSpec.describe Personas::Employer do
  it "pays an hourly employer rate times hours each period" do
    employer = described_class.new(
      name: "A", kind: :w2, frequency: :weekly, compensation: :hourly, rate_cents: 17_00, hours_per_period: 25
    )

    expect(employer.gross_cents_per_period).to eq(425_00)
  end

  it "pays a salaried employer its rate each period, whatever the hours" do
    employer = described_class.new(
      name: "A", kind: :w2, frequency: :monthly, compensation: :salaried, rate_cents: 800_00, hours_per_period: 35
    )

    expect(employer.gross_cents_per_period).to eq(800_00)
  end

  it "pays a gig employer its rate per trip" do
    employer = described_class.new(
      name: "A", kind: :gig, frequency: :weekly, compensation: :per_trip, rate_cents: 12_00,
      hours_per_period: 6, gig_trips_per_period: 15, gig_miles_per_trip: 8
    )

    expect(employer.gross_cents_per_period).to eq(180_00)
  end
end
