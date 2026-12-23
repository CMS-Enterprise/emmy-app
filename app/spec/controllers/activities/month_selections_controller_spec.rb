require "rails_helper"

RSpec.describe Activities::MonthSelectionsController, type: :controller do
  include_context "activity_hub"

  render_views

  let(:activity_flow) do
    create(:activity_flow,
      activity_flow_invitation: create(:activity_flow_invitation),
      volunteering_activities_count: 0,
      work_program_activities_count: 0,
      education_activities_count: 0,
      reporting_window_months: 3)
  end
  let(:first_month) { activity_flow.reporting_months.first }
  let(:last_month) { activity_flow.reporting_months.last }
  let(:volunteering_activity) do
    create(:volunteering_activity, activity_flow: activity_flow, selected_months: [ first_month, last_month ])
  end

  before do
    session[:flow_id] = activity_flow.id
    session[:flow_type] = :activity
    create(:volunteering_activity_month, volunteering_activity: volunteering_activity, month: first_month, hours: 15)
    create(:volunteering_activity_month, volunteering_activity: volunteering_activity, month: last_month, hours: 20)
  end

  describe "GET #edit" do
    let(:months_required_text) do
      "#{I18n.t("activities.hub.months_required_label")} #{I18n.t("activities.hub.months_required_any", count: activity_flow.required_month_count)}"
    end

    context "with a community service activity" do
      before { get :edit, params: { community_service_id: volunteering_activity.id } }

      it "shows the agency and reporting window in the tracked community service answer" do
        rendered = Capybara.string(response.body)
        answer = "activities.common_questions.no_work_in_reporting_window"

        expect(rendered).to have_selector(
          'button[aria-expanded="false"][data-action="click->common-questions#view"][data-page="community_service_month_selection"][data-section-identifier="no_work_in_reporting_window"]',
          text: I18n.t("activities.community_service.common_questions.no_work_in_reporting_window.title")
        )
        expect(rendered).to have_text(I18n.t("#{answer}.body",
          agency_name: I18n.t("shared.agency_full_name.sandbox"), reporting_period: activity_flow.reporting_window_display))
        expect(rendered).to have_text(I18n.t("#{answer}.other_activities"))
      end

      it "shows how many months can be chosen from the reporting period" do
        expect(Capybara.string(response.body)).to have_selector("p", text: months_required_text, exact_text: true, normalize_ws: true)
      end

      context "with an invitation for the last complete month" do
        let(:activity_flow) do
          create(:activity_flow, activity_flow_invitation: create(:activity_flow_invitation, verification_range: "last_complete_month"))
        end

        it "hides the months required" do
          expect(response).to have_http_status(:ok)
          expect(Capybara.string(response.body)).to have_no_text(I18n.t("activities.hub.months_required_label"))
        end
      end
    end

    context "with a work program activity" do
      let(:work_program_activity) { create(:work_program_activity, activity_flow: activity_flow, selected_months: []) }

      before { get :edit, params: { work_program_id: work_program_activity.id } }

      it "shows and tracks the work program question about the reporting window" do
        expect(Capybara.string(response.body)).to have_selector(
          'button[aria-expanded="false"][data-action="click->common-questions#view"][data-page="work_program_month_selection"][data-section-identifier="no_work_in_reporting_window"]',
          text: I18n.t("activities.work_programs.common_questions.no_work_in_reporting_window.title")
        )
      end

      it "shows how many months can be chosen from the reporting period" do
        expect(Capybara.string(response.body)).to have_selector("p", text: months_required_text, exact_text: true, normalize_ws: true)
      end
    end
  end

  it "stages the new selection and preserves the saved months and hours" do
    patch :update, params: {
      community_service_id: volunteering_activity.id,
      from_edit: 1,
      volunteering_activity: { selected_months: [ "", last_month.iso8601 ] }
    }

    expect(volunteering_activity.reload.selected_months).to eq([ first_month, last_month ])
    expect(volunteering_activity.editable_months).to eq([ last_month ])
    expect(volunteering_activity.activity_months.order(:month).pluck(:hours)).to eq([ 15, 20 ])
    expect(response).to redirect_to(edit_activities_flow_community_service_month_path(
      community_service_id: volunteering_activity, id: 0, from_edit: 1))
  end

  context "when a community service month selection is submitted empty" do
    let(:first_revision) do
      volunteering_activity.select_months_for_edit!([ first_month ])
      volunteering_activity.month_edit_revision
    end
    let(:submission_params) do
      {
        community_service_id: volunteering_activity.id,
        from_edit: 1,
        month_edit_revision: first_revision,
        volunteering_activity: { selected_months: [ "" ] }
      }
    end

    it "renders the selection error for the current revision" do
      patch :update, params: submission_params

      expect(response).to have_http_status(:unprocessable_content)
      expect(Capybara.string(response.body)).to have_text(I18n.t("activities.month_selections.edit.error_body"))
      expect(volunteering_activity.reload.month_edit_revision).to eq(first_revision)
    end

    it "redirects a stale submission and preserves the newer selection" do
      params_from_old_tab = submission_params
      volunteering_activity.select_months_for_edit!([ last_month ])
      patch :update, params: params_from_old_tab

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(activities_flow_root_path)
      expect(volunteering_activity.reload.editable_months).to eq([ last_month ])
    end
  end
end
