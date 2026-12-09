require "rails_helper"

RSpec.describe "Aggregators::AggregatorReports::AggregatorReport Gigs Filter", type: :service do
  include ArgyleApiHelper
  include Aggregators::ResponseObjects
  include ActiveSupport::Testing::TimeHelpers

  let(:account_id) { "account-123" }
  let(:flow) { create(:activity_flow) }
  let!(:payroll_account) do
    create(:payroll_account, :argyle_fully_synced, aggregator_account_id: account_id, flow: flow)
  end
  let(:argyle_service) { Aggregators::Sdk::ArgyleService.new(:sandbox) }

  let(:report) do
    Aggregators::AggregatorReports::ArgyleReport.new(
      payroll_accounts: [ payroll_account ],
      argyle_service: argyle_service
    )
  end

  it "filters gigs by employment_id" do
    # Mock data
    emp1 = Aggregators::ResponseObjects::Employment.new(account_id: account_id, employment_matching_id: "emp1")
    emp2 = Aggregators::ResponseObjects::Employment.new(account_id: account_id, employment_matching_id: "emp2")

    gig1 = Aggregators::ResponseObjects::Gig.new(account_id: account_id, employment_id: "emp1")
    gig2 = Aggregators::ResponseObjects::Gig.new(account_id: account_id, employment_id: "emp2")
    gig_no_id = Aggregators::ResponseObjects::Gig.new(account_id: account_id, employment_id: nil)
    gig_other_account = Aggregators::ResponseObjects::Gig.new(account_id: "other", employment_id: "emp1")

    report.instance_variable_set(:@employments, [ emp1, emp2 ])
    report.instance_variable_set(:@gigs, [ gig1, gig2, gig_no_id, gig_other_account ])
    report.instance_variable_set(:@identities, [])
    report.instance_variable_set(:@incomes, [])
    report.instance_variable_set(:@paystubs, [])

    reports = report.find_account_reports(account_id)

    expect(reports.size).to eq(2)

    report1 = reports.find { |r| r.employment_id_filter == "emp1" }
    report2 = reports.find { |r| r.employment_id_filter == "emp2" }

    expect(report1.gigs).to contain_exactly(gig1, gig_no_id)
    expect(report2.gigs).to contain_exactly(gig2, gig_no_id)
  end
end
