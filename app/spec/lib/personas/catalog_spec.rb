require "rails_helper"

RSpec.describe Personas::Catalog do
  describe ".all" do
    it "covers every LA scenario except quarterly pay (scenario 2, waiting on LA)" do
      expect(described_class.all.map(&:la_scenario).uniq).to contain_exactly(1, 3, 4, 5, 6, 7)
    end

    it "splits LA scenario 7 into its three threshold outcomes" do
      scenario_seven = described_class.all.select { |persona| persona.la_scenario == 7 }

      expect(scenario_seven.map(&:key)).to contain_exactly(:low_hours_and_income, :low_hours, :low_income)
    end

    it "has unique keys" do
      keys = described_class.all.map(&:key)

      expect(keys).to eq(keys.uniq)
    end

    it "has unique trigger names, ignoring case" do
      triggers = described_class.all.map { |persona| persona.trigger_first_name.downcase }

      expect(triggers).to eq(triggers.uniq)
    end
  end

  describe ".find" do
    it "returns the persona with that key" do
      expect(described_class.find(:w2_weekly).trigger_first_name).to eq("W2Weekly")
    end

    it "returns nil for an unknown key" do
      expect(described_class.find(:nobody)).to be_nil
    end
  end

  describe ".find_by_trigger" do
    it "matches the trigger first name case-insensitively" do
      expect(described_class.find_by_trigger("w2daily").key).to eq(:w2_daily)
    end

    it "returns nil for a name that is not a trigger" do
      expect(described_class.find_by_trigger("Nobody")).to be_nil
    end

    it "returns nil for a blank name" do
      expect(described_class.find_by_trigger(nil)).to be_nil
    end
  end
end
