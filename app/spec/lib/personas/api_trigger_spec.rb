require "rails_helper"

RSpec.describe Personas::ApiTrigger do
  describe ".persona_for" do
    before do
      allow(Rails.application.config).to receive(:is_internal_environment).and_return(true)
    end

    it "gives the catalog persona for '<trigger> Persona'" do
      expect(described_class.persona_for(first_name: "W2Daily", last_name: "Persona"))
        .to eq(Personas::Catalog.find(:w2_daily))
    end

    it "matches the first name case-insensitively and ignores surrounding spaces" do
      expect(described_class.persona_for(first_name: " w2daily ", last_name: "Persona").key).to eq(:w2_daily)
    end

    it "matches the last name case-insensitively and ignores surrounding spaces" do
      [ "persona", "PERSONA", " Persona " ].each do |last_name|
        expect(described_class.persona_for(first_name: "W2Daily", last_name: last_name)&.key)
          .to eq(:w2_daily), "expected #{last_name.inspect} to match"
      end
    end

    it "gives nil for any other last name" do
      [ "Personas", "Doe", "" ].each do |last_name|
        expect(described_class.persona_for(first_name: "W2Daily", last_name: last_name))
          .to be_nil, "expected #{last_name.inspect} not to match"
      end
    end

    it "gives nil for a first name that is not in the catalog" do
      expect(described_class.persona_for(first_name: "Maria", last_name: "Persona")).to be_nil
    end

    it "gives nil for nil names" do
      expect(described_class.persona_for(first_name: nil, last_name: "Persona")).to be_nil
      expect(described_class.persona_for(first_name: "W2Daily", last_name: nil)).to be_nil
    end

    it "gives nil outside internal environments" do
      allow(Rails.application.config).to receive(:is_internal_environment).and_return(false)

      expect(described_class.persona_for(first_name: "W2Daily", last_name: "Persona")).to be_nil
    end
  end
end
