require "rails_helper"

RSpec.describe "stub_persona" do # rubocop:disable RSpec/DescribeClass -- tests a spec helper in spec/support/persona_helper.rb
  include PersonaHelper

  def fetched_report(account_ids, range)
    flow = create(:cbv_flow)
    payroll_accounts = account_ids.map do |account_id|
      create(:payroll_account, :argyle_fully_synced, flow: flow, aggregator_account_id: account_id)
    end
    report = Aggregators::AggregatorReports::ArgyleReport.new(
      payroll_accounts: payroll_accounts,
      argyle_service: Aggregators::Sdk::ArgyleService.new("sandbox"),
      days_to_fetch_for_w2: 90,
      days_to_fetch_for_gig: 90,
      reporting_date_range: range
    )
    report.fetch
    report
  end

  it "answers the real Argyle service with the persona's data, for the dates the report asks for" do
    account_ids = stub_persona(:w2_weekly)

    report = fetched_report(account_ids, Date.new(2026, 3, 1)..Date.new(2026, 3, 31))

    expect(account_ids).to eq([ "persona-w2_weekly-0" ])
    expect(report.employments.map(&:employer_name)).to eq([ "Riverbend Grocery" ])
    expect(report.paystubs.map(&:pay_date)).to contain_exactly("2026-03-03", "2026-03-10", "2026-03-17", "2026-03-24", "2026-03-31")
  end

  it "stubs every account of a multi-employer persona, with gigs" do
    account_ids = stub_persona(:w2_plus_gig)

    report = fetched_report(account_ids, Date.new(2026, 3, 1)..Date.new(2026, 3, 31))

    expect(report.employments.map(&:employer_name)).to contain_exactly("Bullseye Retail", "Zoom Rides")
    # Weekly periods ending Mar 3, 10, 17, 24 and 31, 15 trips each
    expect(report.gigs.size).to eq(75)
  end

  it "rejects a persona that is not in the catalog" do
    expect { stub_persona(:w2_nobody) }.to raise_error(KeyError, /w2_nobody/)
  end
end
