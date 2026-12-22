require "rails_helper"

RSpec.describe LauncherController, type: :controller do
  render_views

  before { request.host = "localhost" }

  describe "GET #launcher" do
    before { get :launcher }

    it "offers the four questions and every persona without an advanced launcher" do
      page = Capybara.string(response.body)
      expect(page).to have_selector("h2", text: "1. Agency")
      expect(page).to have_selector("h2", text: "2. Invitation Type")
      expect(page).to have_selector("h2", text: "3. Persona Data")
      expect(page).to have_selector("h2", text: "4. Overrides")
      expect(page).to have_select("Test persona", with_options: [ "Dedupe Testuser — Duplicate enrollment records" ])
      expect(page).not_to have_link("Advanced launcher")
    end
  end

  describe "POST #create" do
    subject(:launch) { post :create, params: launch_params, as: :json }

    let(:launch_params) { { client_agency_id: "la_ldh", invitation_type: "employment", persona: "lynette" } }
    let(:invitation) { ActivityFlowInvitation.last }

    it "uses the API to create LA employment with exactly its indexing fields" do
      expect { launch }.to change(ActivityFlowInvitation, :count).by(1).and change(CbvFlowInvitation, :count).by(1)
      expect(response).to have_http_status(:ok)
      expect(invitation).to be_employment_focused
      expect(invitation.cbv_applicant).to have_attributes(first_name: "Lynette", last_name: "Oyola", individual_id: "123456789", date_of_birth: nil, doc_id: nil)
      expect(response.parsed_body.fetch("url")).to include("/activities/start/#{invitation.auth_token}")
      expect(response.parsed_body.fetch("url")).not_to include("reporting_window")
    end

    context "LA unpaid-only" do
      let(:launch_params) { super().merge(invitation_type: "unpaid_work", persona: "enrollment_only_jordan") }

      it "preserves the fake persona and sends date of birth with the name and ID" do
        launch
        expect(response).to have_http_status(:ok)
        expect(invitation).to be_unpaid_work_only
        expect(invitation).not_to be_employment_focused
        expect(invitation.cbv_applicant).to have_attributes(first_name: "Jordan", last_name: "Testuser", individual_id: "123456789", date_of_birth: Date.new(1995, 6, 12))
      end
    end

    context "LA income" do
      let(:launch_params) { super().merge(invitation_type: "income") }

      it "uses v1 with only doc_id" do
        launch
        expect(response).to have_http_status(:ok)
        expect(CbvFlowInvitation.last.cbv_applicant).to have_attributes(doc_id: "123456789", first_name: nil, last_name: nil, date_of_birth: nil, individual_id: nil)
        expect(ActivityFlowInvitation.count).to eq(0)
      end
    end

    context "income overrides" do
      let(:launch_params) { super().merge(invitation_type: "income", overrides: { session_timeout_minutes: "5" }) }

      it "persists the timeout using the v1 API" do
        launch
        expect(response).to have_http_status(:ok)
        expect(CbvFlowInvitation.last.development_overrides).to eq("session_timeout_minutes" => "5")
      end
    end

    context "NH income" do
      let(:launch_params) { super().merge(client_agency_id: "nh_dhhs", invitation_type: "income") }

      it "sends names, case number, and date of birth" do
        launch
        expect(response).to have_http_status(:ok)
        expect(CbvFlowInvitation.last.cbv_applicant).to have_attributes(first_name: "Lynette", last_name: "Oyola", case_number: "123456789", date_of_birth: Date.new(1988, 10, 24))
      end
    end

    context "generic income" do
      let(:launch_params) { { client_agency_id: "la_ldh", invitation_type: "generic_income" } }

      it "returns a generic URL without creating records" do
        expect { launch }.not_to change { [ CbvApplicant.count, CbvFlowInvitation.count, ActivityFlowInvitation.count, User.count ] }
        expect(response.parsed_body.fetch("url")).to include("/cbv/links/la_ldh")
      end
    end

    context "unsupported agency/invitation pair" do
      let(:launch_params) { super().merge(client_agency_id: "nh_dhhs") }

      it "rejects it without creating an invitation" do
        expect { launch }.not_to change(CbvFlowInvitation, :count)
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    context "invalid persona" do
      let(:launch_params) { super().merge(persona: "unknown") }

      it "rejects it without creating an invitation" do
        expect { launch }.not_to change(CbvFlowInvitation, :count)
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    context "overrides" do
      let(:launch_params) do
        super().merge(overrides: { reporting_window: "renewal", reporting_window_months: "6", renewal_required_months: "4", reporting_window_start: "2026-06-01", session_timeout_minutes: "5" })
      end

      it "stores overrides through the API and applies them when the invitation is opened" do
        launch
        expect(response).to have_http_status(:ok)
        flow = ActivityFlow.create_from_invitation(invitation, "device")
        expect(flow).to have_attributes(reporting_window_type: "renewal", reporting_window_months: 6, renewal_required_months: 4)
        expect(flow.reporting_window_range).to eq(Date.new(2026, 6, 1)..Date.new(2026, 11, 30))
        expect(invitation.development_overrides.fetch("session_timeout_minutes")).to eq("5")
      end
    end

    context "invalid overrides" do
      let(:launch_params) { super().merge(overrides: { reporting_window_months: "0" }) }

      it "returns the API validation error without creating an invitation" do
        expect { launch }.not_to change(CbvFlowInvitation, :count)
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.fetch("errors").first.fetch("field")).to eq("development_overrides.reporting_window_months")
      end
    end

    context "behind an HTTPS proxy" do
      before do
        request.headers["X-Forwarded-Proto"] = "https"
        request.headers["X-Forwarded-Host"] = "www.example.com"
      end

      it "keeps the returned API path on the preview origin" do
        launch
        expect(response.parsed_body.fetch("url")).to start_with("https://www.example.com/activities/")
      end
    end

    context "outside internal environments" do
      before { allow(Rails.application.config).to receive(:is_internal_environment).and_return(false) }

      it "does not allow launching" do
        expect { launch }.not_to change(CbvFlowInvitation, :count)
        expect(response).to have_http_status(:not_found)
      end
    end
  end
end
