require "rails_helper"

RSpec.describe Activities::WorkProgramsController, type: :controller do
  include_context "activity_hub"

  render_views

  let(:activity_flow) { create(:activity_flow, volunteering_activities_count: 0, work_program_activities_count: 0, education_activities_count: 0, reporting_window_months: 1) }

  before do
    allow(controller).to receive(:track_event).and_call_original
    session[:flow_id] = activity_flow.id
    session[:flow_type] = :activity
  end

  describe "GET #new" do
    let(:rendered) { Capybara.string(response.body) }

    it "renders the form" do
      get :new

      expect(controller).to have_received(:track_event).with(TrackEvent::WorkProgramInfoViewed, work_program_activity_id: nil)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("activities.work_programs.new.title"))
    end

    it "identifies the organization and program names as required" do
      get :new

      expect(rendered).to have_selector("input[name='work_program_activity[organization_name]'][required]")
      expect(rendered).to have_selector("input[name='work_program_activity[program_name]'][required]")
    end

    it "shows the original hints without Common questions for a generic link" do
      get :new

      expect(rendered).to have_text(I18n.t("activities.work_programs.form.organization_name_hint"))
      expect(rendered).to have_text(I18n.t("activities.work_programs.form.program_name_hint"))
      expect(rendered).to have_no_selector("h2", text: I18n.t("activities.common_questions.heading"))
    end

    context "with a tokenized unpaid-work-only flow" do
      let(:questions) { "activities.work_programs.common_questions" }
      let(:agency_name) { I18n.t("shared.agency_full_name.sandbox") }

      before do
        activity_flow.update!(unpaid_work_only: true, activity_flow_invitation: create(:activity_flow_invitation, unpaid_work_only: true))
        get :new
      end

      it "shows the shorter organization and program name hints" do
        expect(rendered).to have_text(I18n.t("activities.work_programs.form.tokenized.organization_name_hint"))
        expect(rendered).to have_text(I18n.t("activities.work_programs.form.tokenized.program_name_hint"))
      end

      it "shows the work program questions and tracks contact guidance" do
        expect(rendered).to have_selector("h2", text: I18n.t("activities.common_questions.heading"))
        expect(rendered).to have_selector(
          'button[aria-expanded="false"][data-action="click->common-questions#view"][data-page="work_program_information"][data-section-identifier="work_program_contact_information"]',
          text: I18n.t("#{questions}.work_program_contact_information.title")
        )
        expect(rendered).to have_text(I18n.t("#{questions}.work_program_contact_information.body", agency_name: agency_name))
        expect(rendered).to have_button(I18n.t("#{questions}.missing_work_program_information.title"))
        expect(rendered).to have_text(I18n.t("activities.common_questions.missing_information.body", agency_name: agency_name))
      end
    end
  end

  describe "POST #create" do
    let(:work_program_params) do
      {
        work_program_activity: {
          organization_name: "Goodwill",
          program_name: "Resume Workshop",
          street_address: "123 Main St",
          street_address_line_2: "Suite 5",
          city: "Baton Rouge",
          state: "LA",
          zip_code: "70802",
          contact_name: "Casey Doe",
          contact_email: "casey@example.com",
          contact_phone_number: "555-555-1234"
        }
      }
    end

    it "creates a work program activity and redirects to the first month screen" do
      expect do
        post :create, params: work_program_params
      end.to change(activity_flow.work_program_activities, :count).by(1)

      expect(controller).to have_received(:track_event).with(TrackEvent::WorkProgramInfoSubmitted, work_program_activity_id: WorkProgramActivity.last.id)
      expect(WorkProgramActivity.last.organization_name).to eq("Goodwill")
      expect(WorkProgramActivity.last.program_name).to eq("Resume Workshop")
      expect(WorkProgramActivity.last.activity_flow).to eq(activity_flow)
      created_activity = activity_flow.work_program_activities.order(:id).last
      expect(response).to redirect_to(edit_activities_flow_work_program_month_path(work_program_id: created_activity.id, id: 0))
    end

    it "creates the activity as a draft" do
      post :create, params: work_program_params

      activity = activity_flow.work_program_activities.last
      expect(activity.draft).to be(true)
    end

    context "with a one-month tokenized application" do
      before do
        activity_flow.update!(activity_flow_invitation: create(:activity_flow_invitation), reporting_window_type: "application")
      end

      it "starts with the first hours screen" do
        post :create, params: work_program_params

        activity = activity_flow.work_program_activities.sole
        expect(activity.selected_months).to eq([])
        expect(response).to redirect_to(edit_activities_flow_work_program_month_path(work_program_id: activity.id, id: 0))
      end
    end

    it "redirects to month 0 when total hours are below the threshold" do
      create(:volunteering_activity, activity_flow: activity_flow, organization_name: "Local Food Bank", hours: 78)

      post :create, params: work_program_params

      created_activity = activity_flow.work_program_activities.order(:id).last
      expect(response).to redirect_to(edit_activities_flow_work_program_month_path(work_program_id: created_activity.id, id: 0))
    end

    it "redirects to month 0 when threshold met but only via self-attested data" do
      create(:volunteering_activity, activity_flow: activity_flow, organization_name: "Local Food Bank", hours: 79)

      post :create, params: work_program_params

      created_activity = activity_flow.work_program_activities.order(:id).last
      expect(response).to redirect_to(edit_activities_flow_work_program_month_path(work_program_id: created_activity.id, id: 0))
    end

    it "redirects to month 0 when threshold is met via validated data" do
      result = ActivityFlowProgressCalculator::OverallResult.new(
        total_hours: 80,
        meets_requirements: true,
        meets_routing_requirements: true
      )
      allow(controller).to receive(:progress_calculator).and_return(instance_double(ActivityFlowProgressCalculator, overall_result: result))

      post :create, params: work_program_params

      created_activity = activity_flow.work_program_activities.order(:id).last
      expect(response).to redirect_to(edit_activities_flow_work_program_month_path(work_program_id: created_activity.id, id: 0))
    end
  end

  describe "invalid information" do
    it "tracks failed creation without submitting or counting another view" do
      post :create, params: { work_program_activity: { program_name: "" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(controller).to have_received(:track_event).once.with(
        TrackEvent::WorkProgramInfoValidationFailed,
        work_program_activity_id: nil, error_fields: %w[organization_name program_name]
      )
    end

    it "tracks failed edits with navigation context via the shared helper" do
      activity = create(:work_program_activity, activity_flow: activity_flow)
      expect(EventTrackingJob).to receive(:perform_later).with(
        TrackEvent::WorkProgramInfoValidationFailed, anything,
        hash_including(work_program_activity_id: activity.id, error_fields: %w[program_name],
          cbv_flow_id: activity_flow.id, cbv_applicant_id: activity_flow.cbv_applicant_id,
          invitation_id: activity_flow.invitation_id, client_agency_id: activity_flow.cbv_applicant.client_agency_id,
          from_edit: "1", from_review: "1", flow_type: "ce", time: kind_of(Integer))
      )

      patch :update, params: { id: activity.id, from_edit: 1, from_review: 1, work_program_activity: { program_name: "" } }

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "GET #edit" do
    let(:work_program_activity) { create(:work_program_activity, activity_flow: activity_flow) }

    it "renders the edit form" do
      get :edit, params: { id: work_program_activity.id }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("activities.work_programs.edit_title"))
      expect(controller).to have_received(:track_event).with(TrackEvent::WorkProgramInfoViewed, work_program_activity_id: work_program_activity.id)
    end
  end

  describe "PATCH #update" do
    let(:work_program_activity) { create(:work_program_activity, activity_flow: activity_flow) }

    it "updates the activity and redirects to month 0" do
      patch :update, params: { id: work_program_activity.id, work_program_activity: { contact_name: "Taylor Smith" } }

      expect(controller).to have_received(:track_event).with(TrackEvent::WorkProgramInfoSubmitted, work_program_activity_id: work_program_activity.id)
      expect(work_program_activity.reload.contact_name).to eq("Taylor Smith")
      expect(response).to redirect_to(edit_activities_flow_work_program_month_path(work_program_id: work_program_activity.id, id: 0))
    end

    it "redirects to review when from_review is present" do
      patch :update, params: { id: work_program_activity.id, from_review: 1, work_program_activity: { contact_name: "Taylor Smith" } }

      expect(response).to redirect_to(review_activities_flow_work_program_path(id: work_program_activity))
    end

    it "threads from_edit through to the redirect" do
      patch :update, params: { id: work_program_activity.id, from_edit: 1, work_program_activity: { contact_name: "Taylor Smith" } }

      expect(response).to redirect_to(edit_activities_flow_work_program_month_path(work_program_id: work_program_activity.id, id: 0, from_edit: 1))
    end

    it "threads from_edit through the from_review redirect" do
      patch :update, params: { id: work_program_activity.id, from_review: 1, from_edit: 1, work_program_activity: { contact_name: "Taylor Smith" } }

      expect(response).to redirect_to(review_activities_flow_work_program_path(id: work_program_activity, from_edit: 1))
    end

    context "with a tokenized activity created before month selection" do
      before do
        activity_flow.update!(activity_flow_invitation: create(:activity_flow_invitation), reporting_window_months: 2)
      end

      it "continues from program information directly to hours" do
        patch :update, params: { id: work_program_activity.id, work_program_activity: { contact_name: "Taylor Smith" } }

        expect(response).to redirect_to(edit_activities_flow_work_program_month_path(work_program_id: work_program_activity, id: 0))
      end
    end
  end

  describe "GET #review" do
    let(:work_program_activity) { create(:work_program_activity, activity_flow: activity_flow) }

    before do
      activity_flow.reporting_months.each do |month|
        create(:work_program_activity_month, work_program_activity: work_program_activity, month: month.beginning_of_month, hours: 10)
      end
    end

    it "renders the review page" do
      get :review, params: { id: work_program_activity.id }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(work_program_activity.program_name)
      expect(controller).to have_received(:track_event).with(TrackEvent::WorkProgramReviewViewed, work_program_activity_id: work_program_activity.id)
    end

    it "includes an edit link for each month" do
      get :review, params: { id: work_program_activity.id }

      expect(response.body).to include(I18n.t("activities.summary.monthly_details"))
      expect(response.body).to include(I18n.t("activities.work_programs.review.community_engagement_hours"))
      expect(response.body).to include(
        edit_activities_flow_work_program_month_path(work_program_id: work_program_activity, id: 0, from_review: 1)
      )
    end

    it "gives the organization edit link an accessible name when there is an organization name" do
      work_program_activity.update!(organization_name: "Goodwill")

      get :review, params: { id: work_program_activity.id }

      rendered = Capybara.string(response.body)
      edit_link = rendered.find_link(I18n.t("activities.hub.edit"),
        href: edit_activities_flow_work_program_path(id: work_program_activity, from_review: 1))

      expect(edit_link.text).to eq(I18n.t("activities.hub.edit"))
      expect(edit_link["aria-label"]).to eq(
        I18n.t("activities.employment.review.edit_employer", employer_name: "Goodwill")
      )
    end

    context "with previously uploaded documents" do
      before do
        Rails.application.config.active_storage.service = :local
        work_program_activity.document_uploads.attach(
          io: StringIO.new("%PDF-1.4"),
          filename: "verification.pdf",
          content_type: "application/pdf"
        )
      end

      it "renders the uploaded documents section with an edit link" do
        get :review, params: { id: work_program_activity.id }

        expect(response.body).to include(I18n.t("activities.document_uploads.heading", document_count: 1))
        expect(response.body).to include("verification.pdf")
        expect(response.body).to include(
          new_activities_flow_work_program_document_upload_path(work_program_id: work_program_activity, from_review: 1)
        )
        expect(response.body).not_to include(I18n.t("activities.document_uploads.remove_file"))
      end
    end

    context "without uploaded documents" do
      it "renders the empty documents section with an edit link" do
        get :review, params: { id: work_program_activity.id, from_edit: 1 }

        documents = Capybara.string(response.body).find(".document-uploads")
        expect(documents).to have_selector("h2", text: I18n.t("activities.document_uploads.heading_empty"), exact_text: true)
        expect(documents).to have_text(I18n.t("activities.document_uploads.empty_state"))
        expect(documents).to have_link(I18n.t("activities.hub.edit"),
          href: new_activities_flow_work_program_document_upload_path(work_program_id: work_program_activity, from_review: 1, from_edit: 1))
      end
    end
  end

  describe "PATCH #save_review" do
    let(:work_program_activity) { create(:work_program_activity, activity_flow: activity_flow) }

    context "with a selected month that still needs hours" do
      before do
        activity_flow.update!(activity_flow_invitation: create(:activity_flow_invitation), reporting_window_months: 2)
        first_month, second_month = activity_flow.reporting_months
        work_program_activity.update!(draft: true, selected_months: [ first_month, second_month ])
        create(:work_program_activity_month, work_program_activity: work_program_activity, month: first_month, hours: 10)
      end

      it "returns to the missing month and keeps the activity a draft" do
        patch :save_review, params: { id: work_program_activity.id, work_program_activity: { additional_comments: "" } }

        expect(response).to redirect_to(edit_activities_flow_work_program_month_path(work_program_id: work_program_activity, id: 1))
        expect(work_program_activity.reload).to be_draft
      end
    end

    it "saves additional comments and redirects to the hub" do
      patch :save_review, params: { id: work_program_activity.id, work_program_activity: { additional_comments: "Some notes" } }

      expect(work_program_activity.reload.additional_comments).to eq("Some notes")
      expect(response).to redirect_to(activities_flow_root_path)
    end

    it "publishes the new activity and queues the added alert" do
      work_program_activity.update!(draft: true)

      patch :save_review, params: { id: work_program_activity.id, work_program_activity: { additional_comments: "" } }

      expect(controller).to have_received(:track_event).with(TrackEvent::WorkProgramReviewSubmitted, work_program_activity_id: work_program_activity.id)
      expect(work_program_activity.reload.draft).to be(false)
      expect(flash[:activity_added]).to eq(:work_programs)
    end

    it "does not queue the added alert when saving an existing activity" do
      patch :save_review, params: { id: work_program_activity.id, from_edit: 1, work_program_activity: { additional_comments: "Updated notes" } }

      expect(flash[:activity_added]).to be_nil
    end
  end

  describe "DELETE #destroy" do
    let!(:work_program_activity) { create(:work_program_activity, activity_flow: activity_flow) }

    it "deletes the activity and redirects to the hub" do
      expect do
        delete :destroy, params: { id: work_program_activity.id }
      end.to change(activity_flow.work_program_activities, :count).by(-1)

      expect(response).to redirect_to(activities_flow_root_path)
    end
  end
end
