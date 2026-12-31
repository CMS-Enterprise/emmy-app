require "rails_helper"

RSpec.describe Personas::Renderers::Argyle do
  let(:half_year) { Date.new(2026, 1, 1)..Date.new(2026, 6, 30) }

  def renderer_for(key, range = half_year)
    described_class.new(persona: Personas::Catalog.find(key), range: range)
  end

  # Answers Argyle's HTTP API from the renderer, so ArgyleService and
  # ArgyleReport run unchanged.
  def stub_argyle_from(renderer)
    json_headers = { "Content-Type" => "application/json" }

    renderer.account_ids.each do |account_id|
      stub_request(:get, %r{/v2/identities}).with(query: hash_including("account" => account_id))
        .to_return(status: 200, body: renderer.identities(account: account_id).to_json, headers: json_headers)
      stub_request(:get, %r{/v2/accounts/#{account_id}\z})
        .to_return(status: 200, body: renderer.account(account: account_id).to_json, headers: json_headers)
      stub_request(:get, %r{/v2/paystubs}).with(query: hash_including("account" => account_id))
        .to_return(status: 200, body: renderer.paystubs(account: account_id).to_json, headers: json_headers)
      stub_request(:get, %r{/v2/gigs}).with(query: hash_including("account" => account_id))
        .to_return(status: 200, body: renderer.gigs(account: account_id).to_json, headers: json_headers)
    end
  end

  def fetched_report_for(renderer, range)
    flow = create(:cbv_flow)
    payroll_accounts = renderer.account_ids.map do |account_id|
      create(:payroll_account, :argyle_fully_synced, flow: flow, aggregator_account_id: account_id)
    end
    report = Aggregators::AggregatorReports::ArgyleReport.new(
      payroll_accounts: payroll_accounts,
      argyle_service: Aggregators::Sdk::ArgyleService.new("sandbox"),
      days_to_fetch_for_w2: 182,
      days_to_fetch_for_gig: 182,
      reporting_date_range: range
    )
    report.fetch
    report
  end

  # Hours and gross earnings per "YYYY-MM", summed across all accounts, from
  # the report's own monthly summary (the numbers the activity calculator uses).
  def monthly_totals(report)
    report.summarize_by_month.values.each_with_object(Hash.new { |h, k| h[k] = { hours: 0.0, cents: 0 } }) do |months, totals|
      months.each do |month, data|
        totals[month][:hours] += data[:total_w2_hours] + data[:total_gig_hours]
        totals[month][:cents] += data[:accrued_gross_earnings]
      end
    end
  end

  describe "output shape" do
    Personas::Catalog.all.each do |persona|
      it "parses #{persona.key} with the real Argyle response objects" do
        renderer = renderer_for(persona.key)

        persona.employers.zip(renderer.account_ids).each do |employer, account_id|
          identity_json = renderer.identities(account: account_id)["results"].sole
          income = Aggregators::ResponseObjects::Income.from_argyle(identity_json)
          employment = Aggregators::ResponseObjects::Employment.from_argyle(
            identity_json, renderer.paystubs(account: account_id)["results"].last, renderer.account(account: account_id)
          )
          identity = Aggregators::ResponseObjects::Identity.from_argyle(identity_json)

          expect(income.pay_frequency).to eq(employer.frequency.to_s)
          expect(employment.employer_name).to eq(employer.name)
          expect(employment.employment_type).to eq(employer.kind)
          expect(employment.status).to eq("employed")
          expect(identity.full_name).to eq("#{persona.trigger_first_name} Persona")
        end
      end
    end

    it "gives fixed account ids that are clearly fake" do
      expect(renderer_for(:multi_employer).account_ids).to eq(%w[persona-multi_employer-0 persona-multi_employer-1])
    end

    it "gives the same ids every time for the same persona and range" do
      first = renderer_for(:w2_weekly).paystubs(account: "persona-w2_weekly-0")
      second = renderer_for(:w2_weekly).paystubs(account: "persona-w2_weekly-0")

      expect(first["results"].map { |paystub| paystub["id"] }).to eq(second["results"].map { |paystub| paystub["id"] })
    end

    it "returns every result on one page" do
      expect(renderer_for(:w2_daily).paystubs(account: "persona-w2_daily-0")["next"]).to be_nil
    end

    it "rejects an account id the persona does not have" do
      expect { renderer_for(:w2_weekly).paystubs(account: "persona-w2_weekly-9") }.to raise_error(KeyError)
    end

    it "renders a W-2 paystub's gross pay, hours and dates as Argyle does" do
      paystub_json = renderer_for(:w2_weekly).paystubs(account: "persona-w2_weekly-0")["results"].last
      paystub = Aggregators::ResponseObjects::Paystub.from_argyle(paystub_json)

      expect(paystub).to have_attributes(
        gross_pay_amount: 425_00,
        hours: 25.0,
        pay_date: "2026-06-30",
        pay_period_start: "2026-06-24",
        pay_period_end: "2026-06-30"
      )
    end

    it "renders an hourly employer's base pay as an hourly rate" do
      identity_json = renderer_for(:w2_weekly).identities(account: "persona-w2_weekly-0")["results"].sole

      expect(Aggregators::ResponseObjects::Income.from_argyle(identity_json))
        .to have_attributes(compensation_amount: 17_00, compensation_unit: "hourly")
    end

    it "renders a salaried employer's base pay as an annual amount" do
      identity_json = renderer_for(:multi_employer).identities(account: "persona-multi_employer-1")["results"].sole

      expect(Aggregators::ResponseObjects::Income.from_argyle(identity_json))
        .to have_attributes(compensation_amount: 9_600_00, compensation_unit: "annual")
    end
  end

  describe "outcomes through ArgyleReport" do
    before { Personas::Catalog.all.each { |persona| stub_argyle_from(renderer_for(persona.key)) } }

    # Margins, not exact thresholds: pay-date alignment moves monthly totals,
    # so each persona is checked against 100 h / $725 (meets) or 60 h / $435
    # (does not meet) in every full month. See the comment in Personas::Catalog.
    Personas::Catalog.all.each do |persona|
      it "puts every full month of #{persona.key} clearly on the #{persona.expected_outcomes[:activity]} side of the thresholds" do
        report = fetched_report_for(renderer_for(persona.key), half_year)
        totals = monthly_totals(report)

        expect(report).to have_fetched
        expect(totals.keys).to match_array(%w[2026-01 2026-02 2026-03 2026-04 2026-05 2026-06])
        totals.each do |month, total|
          clearly_meets = total[:hours] >= 100 || total[:cents] >= 725_00
          clearly_misses = total[:hours] <= 60 && total[:cents] <= 435_00

          if persona.expected_outcomes[:activity] == :meets
            expect(clearly_meets).to be(true), "#{month}: #{total.inspect} is not clearly over a threshold"
          else
            expect(clearly_misses).to be(true), "#{month}: #{total.inspect} is not clearly under both thresholds"
          end
        end
      end
    end

    it "keeps low_hours under the hours line and meets through income" do
      totals = monthly_totals(fetched_report_for(renderer_for(:low_hours), half_year))

      expect(totals.values).to all(satisfy { |total| total[:hours] < 60 && total[:cents] > 725_00 })
    end

    it "keeps low_income under the income line and meets through hours" do
      totals = monthly_totals(fetched_report_for(renderer_for(:low_income), half_year))

      expect(totals.values).to all(satisfy { |total| total[:hours] > 100 && total[:cents] < 435_00 })
    end

    it "parses all 181 daily paystubs of w2_daily" do
      report = fetched_report_for(renderer_for(:w2_daily), half_year)

      expect(report.paystubs.size).to eq(181)
    end

    it "carries w2_plus_gig's mileage into the parsed gigs" do
      report = fetched_report_for(renderer_for(:w2_plus_gig), half_year)

      # 26 weekly periods x 15 trips x 8 miles
      expect(report.gigs.sum(&:mileage)).to eq(3120)
      expect(monthly_totals(report)["2026-03"][:hours]).to be > 0
    end

    it "counts gig hours from trip durations" do
      report = fetched_report_for(renderer_for(:w2_plus_gig), half_year)

      # 26 weekly periods x 6 hours
      expect(report.gigs.sum(&:hours)).to be_within(0.01).of(156)
    end

    it "links every gig to the employment of its account, so the report's employment filter keeps them" do
      report = fetched_report_for(renderer_for(:w2_plus_gig), half_year)
      gig_account_report = report.find_account_report("persona-w2_plus_gig-1")

      expect(report.gigs.map(&:employment_id).uniq).to eq([ gig_account_report.employment_id_filter ])
      expect(gig_account_report.gigs.size).to eq(report.gigs.size)
    end

    it "still gives the right outcome for full months when the range ends mid-month" do
      partial = Date.new(2026, 1, 1)..Date.new(2026, 6, 15)
      renderer = renderer_for(:low_hours_and_income, partial)
      WebMock.reset!
      stub_argyle_from(renderer)

      totals = monthly_totals(fetched_report_for(renderer, partial)).except("2026-06")

      expect(totals.keys).to match_array(%w[2026-01 2026-02 2026-03 2026-04 2026-05])
      expect(totals.values).to all(satisfy { |total| total[:hours] <= 60 && total[:cents] <= 435_00 })
    end
  end
end
