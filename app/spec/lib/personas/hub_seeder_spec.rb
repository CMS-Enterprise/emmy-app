require "rails_helper"

# WebMock blocks every real request in specs, so a seeder that reached Argyle
# would raise here.
RSpec.describe Personas::HubSeeder do
  around { |ex| Timecop.freeze(Date.new(2025, 5, 15), &ex) }

  # Reporting window Mar-Apr 2025.
  def flow_for(key, mode: "hub_data_preloaded")
    invitation = create(:activity_flow_invitation, :with_test_persona, test_persona: key, test_persona_mode: mode)
    create(:activity_flow, reporting_window_months: 2, activity_flow_invitation: invitation)
  end

  describe ".seed" do
    it "gives w2_weekly one published, fully synced Argyle account" do
      flow = flow_for("w2_weekly")

      accounts = described_class.seed(flow)

      account = accounts.sole
      expect(account).to be_a(PayrollAccount::Argyle)
      expect(account).to have_attributes(aggregator_account_id: "persona-w2_weekly-0", draft: false, flow: flow)
      expect(account.reload).to be_sync_succeeded
      expect(account).to have_fully_synced
      expect(account.webhook_events.pluck(:event_name)).to contain_exactly(
        "accounts.connected", "identities.added", "paystubs.fully_synced", "gigs.fully_synced", "users.fully_synced"
      )
    end

    it "persists w2_weekly's employment and monthly summaries through the report" do
      flow = flow_for("w2_weekly")

      described_class.seed(flow)

      expect(flow.activity_flow_employment_summaries.pluck(:employer_name)).to eq([ "Riverbend Grocery" ])
      expect(flow.activity_flow_monthly_summaries.order(:month).pluck(:month))
        .to eq([ Date.new(2025, 3, 1), Date.new(2025, 4, 1) ])
      # Riverbend pays $425 a week (4 or 5 paychecks a month)
      expect(flow.activity_flow_monthly_summaries.pluck(:accrued_gross_earnings_cents)).to all(be >= 1_700_00)
    end

    it "gives multi_employer one account per employer" do
      flow = flow_for("multi_employer")

      described_class.seed(flow)

      expect(flow.payroll_accounts.pluck(:aggregator_account_id))
        .to contain_exactly("persona-multi_employer-0", "persona-multi_employer-1")
      expect(flow.activity_flow_employment_summaries.pluck(:employer_name))
        .to contain_exactly("Harbor Freight Logistics", "Bayou Bookkeeping")
    end

    it "carries w2_plus_gig's gig hours and mileage into the monthly summaries" do
      flow = flow_for("w2_plus_gig")

      described_class.seed(flow)

      gig_account = flow.payroll_accounts.find_by!(aggregator_account_id: "persona-w2_plus_gig-1")
      gig_summaries = flow.activity_flow_monthly_summaries.where(payroll_account: gig_account)
      expect(gig_summaries.count).to eq(2)
      expect(gig_summaries.map(&:total_gig_hours)).to all(be > 0)
      expect(gig_summaries.map(&:total_mileage)).to all(be > 0)
    end

    Personas::Catalog.all.each do |persona|
      expected = persona.expected_outcomes.fetch(:activity)

      it "lands #{persona.key} on the #{expected} side of the activity rule" do
        flow = flow_for(persona.key.to_s)

        described_class.seed(flow)

        expect(flow.payroll_accounts.reload).to all(be_sync_succeeded)
        expect(ActivityFlowProgressCalculator.new(flow.reload).overall_result.meets_requirements)
          .to eq(expected == :meets)
      end
    end

    it "does nothing in user_connects_payroll mode" do
      flow = flow_for("w2_weekly", mode: "user_connects_payroll")

      expect(described_class.seed(flow)).to eq([])
      expect(flow.payroll_accounts).to be_empty
    end

    it "does nothing without a persona" do
      flow = create(:activity_flow, activity_flow_invitation: create(:activity_flow_invitation))

      expect(described_class.seed(flow)).to eq([])
      expect(flow.payroll_accounts).to be_empty
    end

    it "does nothing outside an internal environment" do
      flow = flow_for("w2_weekly")
      allow(Rails.application.config).to receive(:is_internal_environment).and_return(false)

      expect(described_class.seed(flow)).to eq([])
      expect(flow.payroll_accounts).to be_empty
    end

    it "is a no-op when the flow already has payroll accounts" do
      flow = flow_for("w2_weekly")

      described_class.seed(flow)
      second = described_class.seed(flow)

      expect(second).to eq([])
      expect(flow.payroll_accounts.count).to eq(1)
    end

    context "when building the report fails" do
      before do
        allow_any_instance_of(Aggregators::AggregatorReports::ArgyleReport).to receive(:fetch).and_raise("boom")
      end

      it "leaves no accounts behind and raises outside production" do
        flow = flow_for("multi_employer")

        expect { described_class.seed(flow) }.to raise_error("boom")
        expect(PayrollAccount.count).to eq(0)
        expect(WebhookEvent.count).to eq(0)
      end

      it "reports the error, leaves no accounts behind and returns [] in production" do
        flow = flow_for("multi_employer")
        allow(Rails.env).to receive(:production?).and_return(true)
        expect(NewRelic::Agent).to receive(:notice_error).with(an_instance_of(RuntimeError))

        expect(described_class.seed(flow)).to eq([])
        expect(PayrollAccount.count).to eq(0)
      end

      # The override confirmation seeds inside the invitation's row lock.
      it "leaves no accounts behind in production when called inside a caller's transaction" do
        flow = flow_for("multi_employer")
        allow(Rails.env).to receive(:production?).and_return(true)
        allow(NewRelic::Agent).to receive(:notice_error)

        ActiveRecord::Base.transaction { described_class.seed(flow) }

        expect(PayrollAccount.count).to eq(0)
        expect(WebhookEvent.count).to eq(0)
      end
    end
  end
end
