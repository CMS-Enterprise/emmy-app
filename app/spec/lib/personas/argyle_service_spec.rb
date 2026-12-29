require "rails_helper"

RSpec.describe Personas::ArgyleService do
  include ActiveSupport::Testing::TimeHelpers

  subject(:service) { described_class.new(persona: Personas::Catalog.find(:w2_plus_gig), real_service: real_service) }

  let(:real_service) { Aggregators::Sdk::ArgyleService.new("sandbox") }

  # WebMock blocks every real request in specs, so any call that reached
  # Argyle would raise here.
  it "answers ArgyleReport for every persona account without calling Argyle" do
    flow = create(:cbv_flow)
    payroll_accounts = %w[persona-w2_plus_gig-0 persona-w2_plus_gig-1].map do |account_id|
      create(:payroll_account, :argyle_fully_synced, flow: flow, aggregator_account_id: account_id)
    end
    report = Aggregators::AggregatorReports::ArgyleReport.new(
      payroll_accounts: payroll_accounts,
      argyle_service: service,
      days_to_fetch_for_w2: 90,
      days_to_fetch_for_gig: 90,
      reporting_date_range: Date.new(2026, 3, 1)..Date.new(2026, 3, 31)
    )

    report.fetch

    expect(report).to have_fetched
    expect(report.employments.map(&:employer_name)).to contain_exactly("Bullseye Retail", "Zoom Rides")
    expect(report.gigs).not_to be_empty
  end

  it "renders paystubs for the dates it is asked for" do
    service = described_class.new(persona: Personas::Catalog.find(:w2_weekly), real_service: real_service)

    paystubs = service.fetch_paystubs_api(
      account: "persona-w2_weekly-0", from_start_date: Date.new(2026, 3, 1), to_start_date: Date.new(2026, 3, 31)
    )

    expect(paystubs["results"].map { |paystub| paystub["paystub_date"] })
      .to eq(%w[2026-03-03T00:00:00Z 2026-03-10T00:00:00Z 2026-03-17T00:00:00Z 2026-03-24T00:00:00Z 2026-03-31T00:00:00Z])
  end

  it "accepts the dates as strings, as the Argyle API does" do
    service = described_class.new(persona: Personas::Catalog.find(:w2_weekly), real_service: real_service)

    paystubs = service.fetch_paystubs_api(account: "persona-w2_weekly-0", from_start_date: "2026-03-01", to_start_date: "2026-03-31")

    expect(paystubs["results"].size).to eq(5)
  end

  it "treats missing dates as today, as the defaults do" do
    service = described_class.new(persona: Personas::Catalog.find(:w2_weekly), real_service: real_service)

    # Tuesday Mar 31, 2026 is a weekly payday, so today's range holds one paystub.
    paystubs = travel_to(Date.new(2026, 3, 31)) do
      service.fetch_paystubs_api(account: "persona-w2_weekly-0", from_start_date: nil, to_start_date: nil)
    end

    expect(paystubs["results"].map { |paystub| paystub["paystub_date"] }).to eq(%w[2026-03-31T00:00:00Z])
  end

  it "renders gigs for the datetimes it is asked for" do
    gigs = service.fetch_gigs_api(
      account: "persona-w2_plus_gig-1", from_start_datetime: Date.new(2026, 3, 1), to_start_datetime: Date.new(2026, 3, 31)
    )

    # Weekly periods ending Mar 3, 10, 17, 24 and 31, 15 trips each
    expect(gigs["results"].size).to eq(75)
    expect(gigs["results"].map { |gig| Date.parse(gig["start_datetime"]) }).to all(be_between(Date.new(2026, 3, 1), Date.new(2026, 3, 31)))
  end

  it "does not delete a persona account at Argyle" do
    expect(service.delete_account_api(account: "persona-w2_plus_gig-0")).to be_nil
  end

  describe "for an account the persona does not have" do
    # user_connects_payroll mode connects real Argyle sandbox accounts. Until those
    # are mapped to persona employers, they keep their real data.
    it "fetches from the real Argyle service" do
      stub_request(:get, %r{/v2/accounts/real-account-1\z})
        .to_return(status: 200, body: { "id" => "real-account-1" }.to_json, headers: { "Content-Type" => "application/json" })

      expect(service.fetch_account_api(account: "real-account-1")).to eq("id" => "real-account-1")
    end

    it "deletes it at Argyle" do
      delete_request = stub_request(:delete, %r{/v2/accounts/real-account-1\z}).to_return(status: 204)

      service.delete_account_api(account: "real-account-1")

      expect(delete_request).to have_been_requested
    end
  end

  it "passes everything else to the real Argyle service" do
    create_user = stub_request(:post, %r{/v2/users\z})
      .to_return(status: 200, body: { "id" => "user-1", "user_token" => "token-1" }.to_json, headers: { "Content-Type" => "application/json" })

    expect(service.create_user("end-user-1")).to include("user_token" => "token-1")
    expect(create_user).to have_been_requested
    expect(service.webhook_secret).to eq(real_service.webhook_secret)
  end
end
