require "rails_helper"

RSpec.describe Activities::VolunteeringController, type: :controller do
  include_context "activity_hub"

  render_views

  let(:activity_flow) { create(:activity_flow, volunteering_activities_count: 0, work_program_activities_count: 0, education_activities_count: 0, reporting_window_months: 1) }

  before do
    session[:flow_id] = activity_flow.id
    session[:flow_type] = :activity
  end

  describe "GET #new" do
    it "tracks CommunityServiceFlowStarted and CommunityServiceInfoViewed" do
      expect(EventTrackingJob).to receive(:perform_later).with(
        TrackEvent::CommunityServiceFlowStarted,
        anything,
        hash_including(
          cbv_flow_id: activity_flow.id,
          cbv_applicant_id: activity_flow.cbv_applicant_id,
          invitation_id: activity_flow.invitation_id,
          client_agency_id: activity_flow.cbv_applicant.client_agency_id
        )
      )
      expect(EventTrackingJob).to receive(:perform_later).with(
        TrackEvent::CommunityServiceInfoViewed,
        anything,
        hash_including(
          cbv_flow_id: activity_flow.id,
          volunteering_activity_id: nil
        )
      )

      get :new
    end

    it "renders the form with the new title" do
      get :new

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("activities.community_service.new_title"))
      expect(Capybara.string(response.body)).to have_selector('input[name="volunteering_activity[organization_name]"][required]')
    end

    it "omits Common questions for a generic link" do
      get :new

      expect(Capybara.string(response.body)).to have_no_selector("h2", text: I18n.t("activities.common_questions.heading"))
    end

    context "with a tokenized unpaid-work-only flow" do
      let(:questions) { "activities.community_service.common_questions" }
      let(:agency_name) { I18n.t("shared.agency_full_name.sandbox") }
      let(:rendered) { Capybara.string(response.body) }

      before do
        activity_flow.update!(unpaid_work_only: true, activity_flow_invitation: create(:activity_flow_invitation, unpaid_work_only: true))
        get :new
      end

      it "shows the organization questions and tracks coordinator guidance" do
        expect(rendered).to have_selector("h2", text: I18n.t("activities.common_questions.heading"))
        expect(rendered).to have_selector(
          'button[aria-expanded="false"][data-action="click->common-questions#view"][data-page="community_service_information"][data-section-identifier="coordinator_contact_information"]',
          text: I18n.t("#{questions}.coordinator_contact_information.title")
        )
        expect(rendered).to have_text(I18n.t("#{questions}.coordinator_contact_information.body", agency_name: agency_name))
        expect(rendered).to have_button(I18n.t("#{questions}.missing_organization_information.title"))
        expect(rendered).to have_text(I18n.t("activities.common_questions.missing_information.body", agency_name: agency_name))
      end
    end
  end

  describe "POST #create" do
    let(:volunteering_params) { { volunteering_activity: attributes_for(:volunteering_activity) } }
    let(:tracked_flow) { activity_flow }
    let(:perform_tracked_action) { post :create, params: volunteering_params }

    it_behaves_like "tracks an event", TrackEvent::CommunityServiceInfoSubmitted,
      extra_attributes: -> { { volunteering_activity_id: kind_of(Integer) } }

    context "without an organization name" do
      let(:volunteering_params) { { volunteering_activity: attributes_for(:volunteering_activity).except(:organization_name) } }
      let(:perform_tracked_action) { post :create, params: volunteering_params }

      before { post :create, params: volunteering_params }

      it_behaves_like "tracks an event", TrackEvent::CommunityServiceInfoValidationFailed,
        extra_attributes: -> { { volunteering_activity_id: nil, error_fields: [ "organization_name" ] } }

      it "does not create an activity" do
        expect(activity_flow.volunteering_activities).to be_empty
      end

      it "renders the inline validation error" do
        expect(response).to have_http_status(:unprocessable_content)
        expect(Capybara.string(response.body)).to have_selector("#volunteering_activity_organization_name_error",
          text: I18n.t("activerecord.errors.models.volunteering_activity.attributes.organization_name.blank"))
      end
    end

    it "creates a volunteering activity and redirects to hours input" do
      expect do
        post :create, params: volunteering_params
      end.to change(activity_flow.volunteering_activities, :count).by(1)

      activity = activity_flow.volunteering_activities.last
      expect(response).to redirect_to(edit_activities_flow_community_service_month_path(community_service_id: activity, id: 0))
    end

    it "stores submitted fields on the activity" do
      post :create, params: volunteering_params

      activity = activity_flow.volunteering_activities.last
      expected = volunteering_params[:volunteering_activity].slice(
        :organization_name, :street_address, :city, :state, :zip_code,
        :coordinator_name, :coordinator_email
      )
      expect(activity).to have_attributes(expected)
    end

    it "creates the activity as a draft" do
      post :create, params: volunteering_params

      activity = activity_flow.volunteering_activities.last
      expect(activity.draft).to be(true)
    end

    it "stores optional fields when provided" do
      post :create, params: volunteering_params.deep_merge(
        volunteering_activity: {
          street_address_line_2: "Suite 200",
          coordinator_phone_number: "555-1234"
        }
      )

      activity = activity_flow.volunteering_activities.last
      expect(activity.street_address_line_2).to eq("Suite 200")
      expect(activity.coordinator_phone_number).to eq("555-1234")
    end
  end

  describe "GET #edit" do
    let(:volunteering_activity) { create(:volunteering_activity, activity_flow: activity_flow) }

    it "renders the edit form" do
      get :edit, params: { id: volunteering_activity.id }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("activities.community_service.edit_title"))
    end
  end

  describe "PATCH #update" do
    let(:volunteering_activity) { create(:volunteering_activity, activity_flow: activity_flow) }
    let(:tracked_flow) { activity_flow }
    let(:perform_tracked_action) do
      patch :update, params: { id: volunteering_activity.id, volunteering_activity: { organization_name: "Updated Org" } }
    end

    it_behaves_like "tracks an event", TrackEvent::CommunityServiceInfoSubmitted,
      extra_attributes: -> { { volunteering_activity_id: kind_of(Integer) } }

    context "with a blank organization name" do
      let!(:original_name) { volunteering_activity.organization_name }
      let(:perform_tracked_action) do
        patch :update, params: { id: volunteering_activity.id, volunteering_activity: { organization_name: " " } }
      end

      before do
        patch :update, params: { id: volunteering_activity.id, volunteering_activity: { organization_name: " " } }
      end

      it "preserves the saved organization name" do
        expect(volunteering_activity.reload.organization_name).to eq(original_name)
      end

      it_behaves_like "tracks an event", TrackEvent::CommunityServiceInfoValidationFailed,
        extra_attributes: -> { { volunteering_activity_id: kind_of(Integer), error_fields: [ "organization_name" ] } }

      it "renders the inline validation error" do
        expect(response).to have_http_status(:unprocessable_content)
        expect(Capybara.string(response.body)).to have_selector("#volunteering_activity_organization_name_error",
          text: I18n.t("activerecord.errors.models.volunteering_activity.attributes.organization_name.blank"))
      end
    end

    it "updates the activity and redirects to hours input" do
      patch :update, params: { id: volunteering_activity.id, volunteering_activity: { organization_name: "Updated Org" } }

      expect(volunteering_activity.reload.organization_name).to eq("Updated Org")
      expect(response).to redirect_to(edit_activities_flow_community_service_month_path(community_service_id: volunteering_activity, id: 0))
    end

    it "redirects to review when from_review is present" do
      patch :update, params: { id: volunteering_activity.id, from_review: 1, volunteering_activity: { organization_name: "Updated Org" } }

      expect(response).to redirect_to(review_activities_flow_community_service_path(id: volunteering_activity))
    end

    it "threads from_edit through to the redirect" do
      patch :update, params: { id: volunteering_activity.id, from_edit: 1, volunteering_activity: { organization_name: "Updated Org" } }

      expect(response).to redirect_to(edit_activities_flow_community_service_month_path(community_service_id: volunteering_activity, id: 0, from_edit: 1))
    end

    it "threads from_edit through the from_review redirect" do
      patch :update, params: { id: volunteering_activity.id, from_review: 1, from_edit: 1, volunteering_activity: { organization_name: "Updated Org" } }

      expect(response).to redirect_to(review_activities_flow_community_service_path(id: volunteering_activity, from_edit: 1))
    end
  end

  describe "GET #review" do
    let(:volunteering_activity) { create(:volunteering_activity, activity_flow: activity_flow) }
    let(:tracked_flow) { activity_flow }
    let(:perform_tracked_action) { get :review, params: { id: volunteering_activity.id } }

    it_behaves_like "tracks an event", TrackEvent::CommunityServiceReviewViewed,
      extra_attributes: -> { { volunteering_activity_id: kind_of(Integer) } }

    it "renders the review page" do
      get :review, params: { id: volunteering_activity.id }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(volunteering_activity.organization_name)
    end

    it "displays volunteering activity months" do
      create(:volunteering_activity_month, volunteering_activity: volunteering_activity, month: activity_flow.reporting_months.first, hours: 25)

      get :review, params: { id: volunteering_activity.id }

      expect(response.body).to include(I18n.t("activities.summary.monthly_details"))
      expect(response.body).to include(I18n.t("activities.community_service.review.community_engagement_hours"))
      expect(response.body).to include("25")
    end

    it "links each selected month to its own edit form on mobile and desktop" do
      activity_flow.update!(activity_flow_invitation: create(:activity_flow_invitation), reporting_window_months: 3)
      first_month, _, third_month = activity_flow.reporting_months
      volunteering_activity.update!(selected_months: [ third_month, first_month ])
      [ third_month, first_month ].each do |month|
        create(:volunteering_activity_month, volunteering_activity: volunteering_activity, month: month, hours: 25)
      end

      get :review, params: { id: volunteering_activity.id }

      table = Capybara.string(response.body).find("table.activity-review-hours-table")
      [ first_month, third_month ].each_with_index do |month, index|
        month_label = I18n.l(month, format: :month_year)
        edit_path = edit_activities_flow_community_service_month_path(community_service_id: volunteering_activity, id: index, from_review: 1)
        row = table.find("tbody tr", text: month_label)
        links = [ row.find("a.mobile-edit-link"), row.find(".desktop-edit-link a") ]

        expect(links).to all(have_text(I18n.t("activities.community_service.review.edit")))
        expect(links.map { |link| link["href"] }).to all(eq(edit_path))
        expect(links.map { |link| link["aria-label"] }).to all(eq(I18n.t("shared.edit_month", month: month_label)))
      end
    end

    context "with previously uploaded documents" do
      before do
        Rails.application.config.active_storage.service = :local
        volunteering_activity.document_uploads.attach(
          io: StringIO.new("%PDF-1.4"),
          filename: "verification.pdf",
          content_type: "application/pdf"
        )
      end

      it "renders the uploaded documents section with an edit link" do
        get :review, params: { id: volunteering_activity.id }

        expect(response.body).to include(I18n.t("activities.document_uploads.heading", document_count: 1))
        expect(response.body).to include("verification.pdf")
        expect(response.body).to include(
          new_activities_flow_community_service_document_upload_path(community_service_id: volunteering_activity, from_review: 1)
        )
        expect(response.body).not_to include(I18n.t("activities.document_uploads.remove_file"))
      end
    end

    context "without uploaded documents" do
      it "renders the empty documents section with an edit link" do
        get :review, params: { id: volunteering_activity.id, from_edit: 1 }

        documents = Capybara.string(response.body).find(".document-uploads")
        expect(documents).to have_selector("h2", text: I18n.t("activities.document_uploads.heading_empty"), exact_text: true)
        expect(documents).to have_text(I18n.t("activities.document_uploads.empty_state"))
        expect(documents).to have_link(I18n.t("activities.hub.edit"),
          href: new_activities_flow_community_service_document_upload_path(community_service_id: volunteering_activity, from_review: 1, from_edit: 1))
      end
    end
  end

  describe "PATCH #save_review" do
    let(:volunteering_activity) { create(:volunteering_activity, activity_flow: activity_flow) }
    let(:tracked_flow) { activity_flow }

    it "tracks CommunityServiceReviewSubmitted and CommunityServiceFlowCompleted" do
      volunteering_activity.update!(draft: true)

      expect(EventTrackingJob).to receive(:perform_later).with(
        TrackEvent::CommunityServiceReviewSubmitted,
        anything,
        hash_including(cbv_flow_id: activity_flow.id, volunteering_activity_id: volunteering_activity.id)
      )
      expect(EventTrackingJob).to receive(:perform_later).with(
        TrackEvent::CommunityServiceFlowCompleted,
        anything,
        hash_including(cbv_flow_id: activity_flow.id, volunteering_activity_id: volunteering_activity.id)
      )
      expect(EventTrackingJob).to receive(:perform_later).with(
        TrackEvent::HubActivityMarkedComplete,
        anything,
        hash_including(
          cbv_flow_id: activity_flow.id,
          activity_type: :community_service
        )
      )

      patch :save_review, params: { id: volunteering_activity.id, volunteering_activity: { additional_comments: "Some notes" } }
    end

    it "saves additional comments and redirects to the hub" do
      patch :save_review, params: { id: volunteering_activity.id, volunteering_activity: { additional_comments: "Some notes" } }

      expect(volunteering_activity.reload.additional_comments).to eq("Some notes")
      expect(response).to redirect_to(activities_flow_root_path)
    end

    it "publishes the new activity and queues the added alert" do
      volunteering_activity.update!(draft: true)

      expect(EventTrackingJob).to receive(:perform_later).with(
        TrackEvent::CommunityServiceReviewSubmitted,
        anything,
        hash_including(
          cbv_flow_id: activity_flow.id,
          volunteering_activity_id: volunteering_activity.id
        )
      )
      expect(EventTrackingJob).to receive(:perform_later).with(
        TrackEvent::CommunityServiceFlowCompleted,
        anything,
        hash_including(
          cbv_flow_id: activity_flow.id,
          volunteering_activity_id: volunteering_activity.id
        )
      )
      expect(EventTrackingJob).to receive(:perform_later).with(
        TrackEvent::HubActivityMarkedComplete,
        anything,
        hash_including(
          cbv_flow_id: activity_flow.id,
          activity_type: :community_service
        )
      )

      patch :save_review, params: { id: volunteering_activity.id, volunteering_activity: { additional_comments: "" } }

      expect(volunteering_activity.reload.draft).to be(false)
      expect(flash[:activity_added]).to eq(:community_service)
    end

    it "does not queue the added alert when saving an existing activity" do
      patch :save_review, params: { id: volunteering_activity.id, from_edit: 1, volunteering_activity: { additional_comments: "Updated notes" } }

      expect(flash[:activity_added]).to be_nil
      expect(EventTrackingJob).not_to receive(:perform_later).with(
        TrackEvent::HubActivityMarkedComplete,
        anything,
        anything
      )
    end

    it "does not track CommunityServiceFlowCompleted when saving an already-published activity" do
      volunteering_activity.update!(draft: false)

      expect(EventTrackingJob).not_to receive(:perform_later).with(
        TrackEvent::CommunityServiceFlowCompleted,
        anything,
        hash_including(cbv_flow_id: activity_flow.id, volunteering_activity_id: volunteering_activity.id)
      )
      patch :save_review, params: { id: volunteering_activity.id, volunteering_activity: { additional_comments: "Some notes" } }
    end
  end

  describe "DELETE #destroy" do
    let!(:volunteering_activity) { create(:volunteering_activity, activity_flow: activity_flow) }

    it "deletes the activity and redirects to the hub" do
      expect do
        delete :destroy, params: { id: volunteering_activity.id }
      end.to change(activity_flow.volunteering_activities, :count).by(-1)

      expect(response).to redirect_to(activities_flow_root_path)
    end
  end
end
