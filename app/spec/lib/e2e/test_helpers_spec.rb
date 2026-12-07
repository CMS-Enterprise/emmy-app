require "rails_helper"
require "percy/capybara"
require "tempfile"

RSpec.describe E2e::TestHelpers do
  include described_class

  describe "#take_percy_snapshot" do
    let(:page) { instance_double(Capybara::Session) }
    let(:snapshot_name) { "Activity Hub - empty" }
    let(:visual_run) { nil }

    around do |example|
      ClimateControl.modify(PERCY_VISUAL_RUN: visual_run, PERCY_SNAPSHOT_SELECTION: nil, &example)
    end

    before do
      allow(page).to receive(:percy_snapshot)
    end

    it "skips Percy when PERCY_VISUAL_RUN is unset" do
      take_percy_snapshot(snapshot_name)

      expect(page).not_to have_received(:percy_snapshot)
    end

    context "when PERCY_VISUAL_RUN is 1" do
      let(:visual_run) { "1" }

      it "captures the named snapshot" do
        take_percy_snapshot(snapshot_name)

        expect(page).to have_received(:percy_snapshot).with(snapshot_name)
      end

      it "captures only the requested snapshots in CI" do
        Tempfile.create do |selection|
          selection.puts(snapshot_name)
          selection.flush
          ClimateControl.modify(PERCY_SNAPSHOT_SELECTION: selection.path) do
            take_percy_snapshot(snapshot_name)
            take_percy_snapshot("Activity Hub - review and submit")
          end

          expect(page).to have_received(:percy_snapshot).with(snapshot_name).once
          expect(page).to have_received(:percy_snapshot).once
        end
      end
    end
  end
end
