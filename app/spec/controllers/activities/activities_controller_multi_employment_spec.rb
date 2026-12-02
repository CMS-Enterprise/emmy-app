require "rails_helper"

RSpec.describe Activities::ActivitiesController, type: :controller do
  include_context "activity_hub"
  render_views

  let(:applicant) { create(:cbv_applicant, client_agency_id: "sandbox") }
  let(:invitation) { create(:activity_flow_invitation, cbv_applicant: applicant, employment_focused: true) }
  let(:current_flow) { create(:activity_flow, cbv_applicant: applicant, activity_flow_invitation: invitation, employment_focused: true) }

  before do
    session[:flow_id] = current_flow.id
    session[:flow_type] = :activity
  end

  describe "GET #index (employment_focused_review)" do
    context "with multiple employments on one payroll account" do
      let!(:payroll_account) { create(:payroll_account, :argyle_fully_synced, flow: current_flow, aggregator_account_id: "acct-multi") }
      let(:reporting_month) { current_flow.reporting_months.first.beginning_of_month }

      before do
        # Setup multiple employments in the persisted summaries
        create(:activity_flow_employment_summary,
               activity_flow: current_flow,
               payroll_account: payroll_account,
               employment_id: "emp-1",
               employer_name: "Employer One",
               selected: true)

        create(:activity_flow_employment_summary,
               activity_flow: current_flow,
               payroll_account: payroll_account,
               employment_id: "emp-2",
               employer_name: "Employer Two",
               selected: true)

        # Stub the adapter methods to avoid any issues with summary loading or filtering
        # PersistedReportAdapter uses these methods to get data
        allow_any_instance_of(ActivityFlow).to receive(:employment_summaries_by_account_with_fallback).and_return({
          payroll_account.aggregator_account_id => [
            {
              employment_id: "emp-1",
              employer_name: "Employer One",
              employment_type: "w2",
              employment_status: "Employed",
              employment_start_date: 1.year.ago.to_date
            },
            {
              employment_id: "emp-2",
              employer_name: "Employer Two",
              employment_type: "w2",
              employment_status: "Employed",
              employment_start_date: 2.years.ago.to_date
            }
          ]
        })

        # Stub monthly summaries to be empty to avoid component rendering failures with complex data
        allow_any_instance_of(ActivityFlow).to receive(:monthly_summaries_by_account_with_fallback).and_return({
          payroll_account.aggregator_account_id => {}
        })

        get :index
      end

      it "renders both employments from the same account with correct numbering" do
        rendered = Capybara.string(response.body)

        expect(rendered).to have_text(
          I18n.t("activities.activities.employment_focused_review.employment_header", count: 1, employer_name: "Employer One")
        )
        expect(rendered).to have_text(
          I18n.t("activities.activities.employment_focused_review.employment_header", count: 2, employer_name: "Employer Two")
        )
      end
    end

    context "with multiple payroll accounts and manual jobs" do
      let!(:payroll_account_first) { create(:payroll_account, :argyle_fully_synced, flow: current_flow, aggregator_account_id: "acct-1", created_at: 1.day.ago) }
      let!(:payroll_account_second) { create(:payroll_account, :pinwheel_fully_synced, flow: current_flow, aggregator_account_id: "acct-2", created_at: 2.days.ago) }
      let!(:manual_employment_activity) { create(:employment_activity, activity_flow: current_flow, employer_name: "Manual Employer") }

      before do
        create(:activity_flow_employment_summary,
               activity_flow: current_flow,
               payroll_account: payroll_account_first,
               employment_id: "emp-1",
               employer_name: "Argyle Employer",
               selected: true)

        create(:activity_flow_employment_summary,
               activity_flow: current_flow,
               payroll_account: payroll_account_second,
               employment_id: "emp-2",
               employer_name: "Pinwheel Employer A",
               selected: true)

        create(:activity_flow_employment_summary,
               activity_flow: current_flow,
               payroll_account: payroll_account_second,
               employment_id: "emp-3",
               employer_name: "Pinwheel Employer B",
               selected: true)

        get :index
      end

      it "numbers all jobs sequentially across accounts and manual entries" do
        rendered = Capybara.string(response.body)

        # Order is created_at desc, so payroll_account_first comes first
        expect(rendered).to have_text(
          I18n.t("activities.activities.employment_focused_review.employment_header", count: 1, employer_name: "Argyle Employer")
        )
        expect(rendered).to have_text(
          I18n.t("activities.activities.employment_focused_review.employment_header", count: 2, employer_name: "Pinwheel Employer A")
        )
        expect(rendered).to have_text(
          I18n.t("activities.activities.employment_focused_review.employment_header", count: 3, employer_name: "Pinwheel Employer B")
        )
        expect(rendered).to have_text(
          I18n.t("activities.activities.employment_focused_review.employment_header", count: 4, employer_name: "Manual Employer")
        )
      end
    end
  end
end
