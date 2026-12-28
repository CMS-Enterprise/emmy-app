require "rails_helper"

RSpec.describe Activities::Volunteering::MonthsController, type: :controller do
  include_context "activity_hub"

  render_views

  let(:activity_flow) { create(:activity_flow, volunteering_activities_count: 0, work_program_activities_count: 0, education_activities_count: 0, reporting_window_months: 1) }
  let(:volunteering_activity) { create(:volunteering_activity, activity_flow: activity_flow) }

  before do
    session[:flow_id] = activity_flow.id
    session[:flow_type] = :activity
  end

  describe "GET #edit" do
    let(:tracked_flow) { activity_flow }
    let(:perform_tracked_action) { get :edit, params: { community_service_id: volunteering_activity.id, id: 0 } }

    it_behaves_like "tracks an event", TrackEvent::CommunityServiceMonthViewed,
      extra_attributes: -> { { volunteering_activity_id: kind_of(Integer), month_index: 0, month: kind_of(String) } }

    it "does not track an event for an out-of-range month index" do
      expect(EventTrackingJob).not_to receive(:perform_later)

      get :edit, params: { community_service_id: volunteering_activity.id, id: 99 }
    end

    it "redirects to month 0 for an out-of-range month index" do
      get :edit, params: { community_service_id: volunteering_activity.id, id: 99 }

      expect(response).to redirect_to(edit_activities_flow_community_service_month_path(community_service_id: volunteering_activity, id: 0))
    end

    it "omits Common questions for a generic link" do
      get :edit, params: { community_service_id: volunteering_activity.id, id: 0 }

      expect(response).to have_http_status(:ok)
      expect(Capybara.string(response.body)).to have_no_selector("h2", text: I18n.t("activities.common_questions.heading"))
    end

    context "with a tokenized unpaid-work-only flow" do
      before do
        activity_flow.update!(unpaid_work_only: true, activity_flow_invitation: create(:activity_flow_invitation, unpaid_work_only: true))
        get :edit, params: { community_service_id: volunteering_activity.id, id: 0 }
      end

      it "shows and tracks the community service hours answer" do
        rendered = Capybara.string(response.body)

        expect(rendered).to have_selector(
          'button[aria-expanded="false"][data-action="click->common-questions#view"][data-page="community_service_month"][data-section-identifier="calculate_hours"]',
          text: I18n.t("activities.common_questions.calculate_hours.title")
        )
        expect(rendered).to have_text(I18n.t("activities.community_service.common_questions.calculate_hours.body"))
      end
    end

    context "with a pending edit to a saved activity" do
      let(:activity_flow) do
        create(:activity_flow, activity_flow_invitation: create(:activity_flow_invitation),
          volunteering_activities_count: 0, reporting_window_months: 3)
      end
      let(:replacement_month) { activity_flow.reporting_months.second }
      let(:volunteering_activity) do
        create(:volunteering_activity, activity_flow: activity_flow, selected_months: [ activity_flow.reporting_months.first ])
      end

      before do
        volunteering_activity.select_months_for_edit!([ replacement_month ])
        get :edit, params: { community_service_id: volunteering_activity.id, id: 0, from_edit: 1 }
      end

      it "requires exit confirmation and includes the rendered revision in the DELETE link" do
        discard_url = activities_flow_month_edit_path(activity_type: :community_service,
          activity_id: volunteering_activity.id, month_edit_revision: volunteering_activity.month_edit_revision)
        rendered = Capybara.string(response.body)

        expect(rendered).to have_selector("[data-activity-flow-header-confirm-on-exit-value='true']")
        expect(rendered.find("#exit-confirmation-modal")).to have_link(
          I18n.t("activities.activity_header_component.modal.exit_link"), href: discard_url, visible: :all
        ) { |link| link["data-turbo-method"] == "delete" }
      end
    end
  end

  describe "PATCH #update" do
    let(:tracked_flow) { activity_flow }
    let(:perform_tracked_action) do
      patch :update, params: { community_service_id: volunteering_activity.id, id: 0, volunteering_activity_month: { hours: 10 } }
    end

    it_behaves_like "tracks an event", TrackEvent::CommunityServiceMonthSubmitted,
      extra_attributes: -> { { volunteering_activity_id: kind_of(Integer), month_index: 0, month: kind_of(String) } }

    context "when validation fails" do
      let(:perform_tracked_action) do
        patch :update, params: { community_service_id: volunteering_activity.id, id: 0, volunteering_activity_month: { hours: 0 } }
      end

      it_behaves_like "tracks an event", TrackEvent::CommunityServiceMonthValidationFailed,
        extra_attributes: -> {
          { volunteering_activity_id: kind_of(Integer), month_index: 0, month: kind_of(String), error_fields: [ "hours" ] }
        }
    end

    context "with no hours by the last month" do
      let(:activity_flow) { create(:activity_flow, volunteering_activities_count: 0, work_program_activities_count: 0, education_activities_count: 0, reporting_window_months: 3) }

      before do
        create(:volunteering_activity_month, volunteering_activity: volunteering_activity, month: activity_flow.reporting_months.first, hours: 0)
        create(:volunteering_activity_month, volunteering_activity: volunteering_activity, month: activity_flow.reporting_months.second, hours: 0)
        patch :update, params: { community_service_id: volunteering_activity.id, id: 2, volunteering_activity_month: { hours: 0 } }
      end

      it "shows only the inline hours error without saving the last month" do
        expect(response).to have_http_status(:unprocessable_content)
        expect(Capybara.string(response.body)).to have_selector("#volunteering_activity_month_hours_error",
          text: I18n.t("activities.community_service.hours_input.field_error"))
        expect(Capybara.string(response.body)).to have_no_selector(".usa-alert--error")
        expect(volunteering_activity.activity_months.count).to eq(2)
      end
    end

    it "redirects to document upload" do
      patch :update, params: { community_service_id: volunteering_activity.id, id: 0, volunteering_activity_month: { hours: 1 } }

      expect(response).to redirect_to(new_activities_flow_community_service_document_upload_path(community_service_id: volunteering_activity.id))
    end

    context "when validation fails (0 hours on single-month flow)" do
      it "re-renders edit with back_url assigned and back-nav present in HTML" do
        patch :update, params: { community_service_id: volunteering_activity.id, id: 0, volunteering_activity_month: { hours: 0 } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(assigns(:back_url)).to be_present
        expect(response.body).to include("back-nav")
        expect(Capybara.string(response.body)).to have_selector("#volunteering_activity_month_hours_error",
          text: I18n.t("activities.community_service.hours_input.field_error"))
        expect(Capybara.string(response.body)).to have_no_selector(".usa-alert--error")
      end
    end

    context "with multiple reporting months" do
      let(:activity_flow) { create(:activity_flow, volunteering_activities_count: 0, work_program_activities_count: 0, education_activities_count: 0, reporting_window_months: 3) }

      it "advances to next month when hours are blank" do
        patch :update, params: { community_service_id: volunteering_activity.id, id: 0, volunteering_activity_month: { hours: "" } }

        expect(response).to redirect_to(edit_activities_flow_community_service_month_path(community_service_id: volunteering_activity, id: 1))
      end
    end
  end

  describe "PATCH #update with from_review" do
    let(:activity_flow) { create(:activity_flow, volunteering_activities_count: 0, work_program_activities_count: 0, education_activities_count: 0, reporting_window_months: 3) }

    it "redirects back to review instead of advancing to next month" do
      patch :update, params: { community_service_id: volunteering_activity.id, id: 0, from_review: 1, volunteering_activity_month: { hours: 15 } }

      expect(response).to redirect_to(review_activities_flow_community_service_path(id: volunteering_activity))
    end

    it "shows only the inline hours error when an edit would leave every month at zero" do
      create(:volunteering_activity_month, volunteering_activity: volunteering_activity, month: activity_flow.reporting_months.first, hours: 10)
      create(:volunteering_activity_month, volunteering_activity: volunteering_activity, month: activity_flow.reporting_months.second, hours: 0)

      patch :update, params: { community_service_id: volunteering_activity.id, id: 0, from_review: 1, from_edit: 1, volunteering_activity_month: { hours: 0 } }

      rendered = Capybara.string(response.body)
      expect(response).to have_http_status(:unprocessable_content)
      expect(rendered).to have_selector("#volunteering_activity_month_hours_error",
        text: I18n.t("activities.community_service.hours_input.field_error"))
      expect(rendered).to have_no_selector(".usa-alert--error")
    end

    it "allows saving when another month still has hours" do
      create(:volunteering_activity_month, volunteering_activity: volunteering_activity, month: activity_flow.reporting_months.first, hours: 10)
      create(:volunteering_activity_month, volunteering_activity: volunteering_activity, month: activity_flow.reporting_months.second, hours: 5)

      patch :update, params: { community_service_id: volunteering_activity.id, id: 0, from_review: 1, volunteering_activity_month: { hours: 0 } }

      expect(response).to redirect_to(review_activities_flow_community_service_path(id: volunteering_activity))
    end
  end
end
