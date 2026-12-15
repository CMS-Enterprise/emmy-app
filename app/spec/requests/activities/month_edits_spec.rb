require "rails_helper"

RSpec.describe "Editing saved activity months", type: :request do
  include_context "activity_hub"

  let(:invitation) { create(:activity_flow_invitation, client_agency_id: "sandbox", verification_range: "last_12_complete_months") }
  let(:flow) { invitation.activity_flows.sole }
  let(:old_month) { flow.reporting_months.first }
  let(:new_month) { flow.reporting_months.second }
  let(:old_label) { I18n.l(old_month, format: :month_year) }
  let(:new_label) { I18n.l(new_month, format: :month_year) }
  let(:agency) { Rails.application.config.client_agencies["sandbox"] }

  before { get activities_flow_start_path(token: invitation.auth_token) }

  context "with a work program" do
    let(:activity) { create(:work_program_activity, activity_flow: flow, selected_months: [ old_month ]) }
    let(:month_path) { edit_activities_flow_work_program_month_path(work_program_id: activity, id: 0) }
    let(:review_path) { review_activities_flow_work_program_path(id: activity) }
    let(:save_path) { save_review_activities_flow_work_program_path(id: activity) }
    let(:review_params) { { month_edit_revision: activity.reload.month_edit_revision, work_program_activity: { additional_comments: "" } } }

    before do
      activity.activity_months.create!(month: old_month, hours: 5)
      patch activities_flow_work_program_month_selection_path(work_program_id: activity), params: {
        work_program_activity: { selected_months: [ new_month.iso8601 ] }
      }
    end

    it "sends an incomplete edit back to hours entry without changing the report" do
      patch save_path, params: review_params

      expect(response).to redirect_to(month_path)
      expect(activity.reload.selected_months).to eq([ old_month ])
      expect(activity.activity_months.sole).to have_attributes(month: old_month, hours: 5)
    end

    it "publishes the replacement month and hours to the hub, summary, PDF, and JSON" do
      patch activities_flow_work_program_month_path(work_program_id: activity, id: 0), params: {
        month_edit_revision: activity.reload.month_edit_revision, work_program_activity_month: { hours: "17.5" }
      }
      expect(activity.activity_months.sole).to have_attributes(month: old_month, hours: 5)

      get review_path
      expect(Capybara.string(response.body)).to have_selector("tr", text: /#{new_label}.*17\.5/m)
      patch save_path, params: review_params
      expect(activity.reload.selected_months).to eq([ new_month ])
      expect(activity.pending_month_edit).to be_nil
      expect(activity.activity_months.sole).to have_attributes(month: new_month, hours: 17.5)

      expect_updated_report
    end

    def expect_updated_report
      get activities_flow_root_path
      card = Capybara.string(response.body).find(".activity-hub-card", text: activity.program_name)
      expect(card).to have_text(new_label).and have_text("17.5")
      expect(card).to have_no_text(old_label)

      get activities_flow_summary_path
      summary = Capybara.string(response.body)
      expect(summary).to have_selector("tr", text: /#{new_label}.*17\.5/m)
      expect(summary).to have_no_selector("tr", text: old_label)

      get activities_flow_submit_path(format: :pdf)
      expect(response.media_type).to eq("application/pdf")
      pdf_text = extract_pdf_text(response)
      expect(pdf_text).to include(new_label, "17.5")
      expect(pdf_text).not_to include(old_label)

      months = ActivityReportSerializer.new(flow, agency).as_json.dig("ce_report", "activities", "work_program")
      expect(months.keys).to eq([ new_month.strftime("%Y-%m") ])
      expect(months.values.flatten.sole).to include("hours" => 17.5)
    end
  end

  context "with self-attested employment" do
    let(:activity) { create(:employment_activity, activity_flow: flow, selected_months: [ old_month ]) }
    let(:hours_path) { activities_flow_income_employment_month_path(employment_id: activity, id: 0) }
    let(:save_path) { save_review_activities_flow_income_employment_path(id: activity) }
    let(:discard_path) { activities_flow_month_edit_path(activity_type: :employment, activity_id: activity.id) }

    before do
      flow.set_required_month_count!(2)
      activity.activity_months.create!(month: old_month, hours: 5, gross_income: "124.56")
      patch activities_flow_income_employment_month_selection_path(employment_id: activity), params: {
        employment_activity: { selected_months: [ new_month.iso8601 ] }
      }
      patch hours_path, params: {
        month_edit_revision: activity.reload.month_edit_revision,
        employment_activity_month: { hours: "7.5", gross_income: "200.25" }
      }
    end

    it "discards staged employment hours and income and preserves the saved row" do
      expect(activity.reload.editable_month_record(new_month)).to have_attributes(hours: 7.5, gross_income: 200.25)
      delete discard_path, params: { month_edit_revision: activity.month_edit_revision }

      expect(response).to redirect_to(activities_flow_root_path)
      expect(activity.reload.pending_month_edit).to be_nil
      expect(activity.selected_months).to eq([ old_month ])
      expect(activity.activity_months.sole).to have_attributes(month: old_month, hours: 5, gross_income: 124.56)
    end

    it "keeps staged employment values when the discard request has no revision" do
      delete discard_path

      expect(response).to redirect_to(activities_flow_root_path)
      expect(activity.reload.editable_month_record(new_month)).to have_attributes(hours: 7.5, gross_income: 200.25)
    end

    it "saves the replacement employment hours and income together" do
      patch save_path, params: {
        month_edit_revision: activity.reload.month_edit_revision, employment_activity: { additional_comments: "" }
      }

      expect(activity.reload.selected_months).to eq([ new_month ])
      expect(activity.pending_month_edit).to be_nil
      expect(activity.activity_months.sole).to have_attributes(month: new_month, hours: 7.5, gross_income: 200.25)
    end

    it "does not apply another tab's changes from an older activity review" do
      previous_revision = activity.reload.month_edit_revision
      patch hours_path, params: {
        month_edit_revision: previous_revision,
        employment_activity_month: { hours: "8", gross_income: "250" }
      }
      patch save_path, params: { month_edit_revision: previous_revision, employment_activity: { additional_comments: "" } }

      expect(response).to redirect_to(activities_flow_root_path)
      expect(activity.reload.editable_month_record(new_month)).to have_attributes(hours: 8, gross_income: 250)
      expect(activity.activity_months.sole).to have_attributes(month: old_month, hours: 5, gross_income: 124.56)
    end
  end
end
