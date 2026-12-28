require "rails_helper"

RSpec.describe Personas::Persona do
  let(:employer) do
    Personas::Employer.new(
      name: "Riverbend Grocery", kind: :w2, frequency: :weekly, compensation: :hourly,
      rate_cents: 12_50, hours_per_period: 18
    )
  end
  let(:persona) do
    described_class.new(
      key: :example, trigger_first_name: "Example", la_scenario: 4,
      employers: [ employer ], expected_outcomes: { activity: :meets }
    )
  end

  it "always has the last name Persona" do
    expect(persona.last_name).to eq("Persona")
  end

  it "builds its summary from the employer data" do
    expect(persona.summary).to eq("Riverbend Grocery · weekly · ~$225 per pay · ~18 hrs per pay")
  end

  it "joins several employers in the summary" do
    gig = Personas::Employer.new(
      name: "Zoom Rides", kind: :gig, frequency: :weekly, compensation: :per_trip,
      rate_cents: 10_00, hours_per_period: 6, gig_trips_per_period: 12, gig_miles_per_trip: 5
    )
    persona_with_gig = persona.with(employers: [ employer, gig ])

    expect(persona_with_gig.summary).to eq(
      "Riverbend Grocery · weekly · ~$225 per pay · ~18 hrs per pay + " \
      "Zoom Rides (gig) · weekly · ~$120 per pay · ~6 hrs per pay · ~60 miles per pay"
    )
  end
end
