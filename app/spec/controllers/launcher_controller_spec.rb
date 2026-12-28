require "rails_helper"
require "shellwords"

RSpec.describe LauncherController, type: :controller do
  render_views

  before { request.host = "localhost" }

  describe "GET #launcher" do
    before { get :launcher }

    it "offers the four questions and every persona without an advanced launcher" do
      page = Capybara.string(response.body)
      expect(page).to have_selector("h2", text: "1. Agency")
      expect(page).to have_selector("h2", text: "2. Invitation Type")
      expect(page).to have_selector("#invitation-income h3", text: "Emmy Income")
      expect(page).to have_selector("#invitation-income input[type='radio']", count: 2)
      expect(page).to have_selector("#invitation-ce h3", text: "Emmy CE")
      expect(page).to have_selector("#invitation-ce input[type='radio']", count: 3)
      expect(page).to have_selector("h2", text: "3. Persona Data")
      expect(page).to have_selector("h2", text: "4. Overrides")
      expect(page).to have_selector("h1", text: "Emmy launcher 🏆🚀", normalize_ws: true)
      expect(page).to have_field("Emmy Employment", type: "radio")
      expect(page).to have_field("Dedupe Testuser", type: "radio")
      expect(page).to have_button("NSC Test Scenarios")
      expect(page).to have_button("Emmy Education Test Scenarios")
      expect(page).to have_button("Session Settings")
      expect(page).to have_button("Reporting Window")
      expect(page).to have_field("Last complete month", type: "radio")
      expect(page).to have_field("Last 12 complete months", type: "radio")
      expect(page).to have_field("Custom", type: "radio")
      expect(page).to have_no_field("Reporting context")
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
      expect(invitation.verification_range).to eq("last_complete_month")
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

    context "indexing field overrides" do
      let(:launch_params) { super().merge(indexing: indexing) }
      let(:indexing) do
        {
          first_name: "Avery", last_name: "O'Example", individual_id: "000001234",
          date_of_birth: "1992-03-04", case_number: "0005566", doc_id: "0007788",
          client_agency_id: "nh_dhhs"
        }
      end

      it "edits employment indexing values while excluding fields outside the preset" do
        launch
        expect(response).to have_http_status(:ok)
        expect(invitation.cbv_applicant).to have_attributes(client_agency_id: "la_ldh", first_name: "Avery", last_name: "O'Example", individual_id: "000001234", date_of_birth: nil, case_number: nil, doc_id: nil)
      end

      context "partial overrides" do
        let(:indexing) { { individual_id: "000001234" } }

        it "keeps the persona values for fields that were not overridden" do
          launch
          expect(response).to have_http_status(:ok)
          expect(invitation.cbv_applicant).to have_attributes(first_name: "Lynette", last_name: "Oyola", individual_id: "000001234")
        end
      end

      context "LA income" do
        let(:launch_params) { super().merge(invitation_type: "income") }

        it "edits only the document ID and preserves leading zeroes" do
          launch
          expect(response).to have_http_status(:ok)
          expect(CbvFlowInvitation.last.cbv_applicant).to have_attributes(doc_id: "0007788", first_name: nil, last_name: nil, date_of_birth: nil, individual_id: nil, case_number: nil)
        end
      end

      context "NH income" do
        let(:launch_params) { super().merge(client_agency_id: "nh_dhhs", invitation_type: "income") }

        it "edits names, case number, and date of birth" do
          launch
          expect(response).to have_http_status(:ok)
          expect(CbvFlowInvitation.last.cbv_applicant).to have_attributes(first_name: "Avery", last_name: "O'Example", case_number: "0005566", date_of_birth: Date.new(1992, 3, 4), individual_id: nil, doc_id: nil)
        end
      end

      context "LA unpaid-only" do
        let(:launch_params) { super().merge(invitation_type: "unpaid_work") }

        it "edits names, individual ID, and date of birth" do
          launch
          expect(response).to have_http_status(:ok)
          expect(invitation.cbv_applicant).to have_attributes(first_name: "Avery", last_name: "O'Example", individual_id: "000001234", date_of_birth: Date.new(1992, 3, 4), case_number: nil, doc_id: nil)
        end
      end

      context "cURL preview" do
        let(:launch_params) { super().merge(output: "curl") }

        it "includes the edited values and safely quotes names with apostrophes" do
          launch
          arguments = Shellwords.split(response.parsed_body.fetch("curl"))
          expect(JSON.parse(arguments.last).fetch("agency_partner_metadata")).to eq("first_name" => "Avery", "last_name" => "O'Example", "individual_id" => "000001234")
        end
      end

      context "a cleared required field" do
        let(:indexing) { { first_name: "" } }

        it "returns the API validation error instead of restoring the persona value" do
          expect { launch }.not_to change(CbvFlowInvitation, :count)
          expect(response).to have_http_status(:unprocessable_content)
          expect(response.parsed_body.fetch("errors")).to include(a_hash_including("field" => "first_name"))
        end

        context "cURL preview" do
          let(:launch_params) { super().merge(output: "curl") }

          it "preserves the intentionally empty value" do
            launch
            arguments = Shellwords.split(response.parsed_body.fetch("curl"))
            expect(JSON.parse(arguments.last).fetch("agency_partner_metadata")).to include("first_name" => "", "last_name" => "Oyola")
          end
        end
      end
    end

    context "cURL preview" do
      let(:launch_params) { super().merge(output: "curl") }
      let(:arguments) { Shellwords.split(response.parsed_body.fetch("curl")) }
      let(:payload) { JSON.parse(arguments.last) }

      it "shows the employment request without creating invitations or credentials" do
        expect(Launcher::InvitationClient).not_to receive(:create)
        expect { launch }.not_to change { [ User.count, ApiAccessToken.count, CbvApplicant.count, CbvFlowInvitation.count, ActivityFlowInvitation.count ] }
        expect(response).to have_http_status(:ok)
        expect(arguments).to include("http://localhost/api/v2/employment/invitations", "Authorization: Bearer $EMMY_TOKEN")
        expect(payload).to eq(
          "language" => "en",
          "verification_range" => "last_complete_month",
          "agency_partner_metadata" => { "first_name" => "Lynette", "last_name" => "Oyola", "individual_id" => "123456789" },
          "development_overrides" => {}
        )
      end

      context "LA unpaid-only with overrides" do
        let(:launch_params) do
          super().merge(invitation_type: "unpaid_work", verification_range: "last_12_complete_months", overrides: { session_timeout_minutes: "5", unknown: "ignored" })
        end

        it "includes the unpaid flag, date of birth, reporting range, and permitted timeout" do
          launch
          expect(arguments).to include("http://localhost/api/v2/community-engagement/invitations")
          expect(payload).to include("unpaid_work_only" => true, "verification_range" => "last_12_complete_months", "development_overrides" => { "session_timeout_minutes" => "5" })
          expect(payload.fetch("agency_partner_metadata")).to eq("first_name" => "Lynette", "last_name" => "Oyola", "individual_id" => "123456789", "date_of_birth" => "1988-10-24")
        end
      end

      context "LA income" do
        let(:launch_params) { super().merge(invitation_type: "income") }

        it "uses the v1 endpoint and document ID" do
          launch
          expect(arguments).to include("http://localhost/api/v1/invitations")
          expect(payload.fetch("agency_partner_metadata")).to eq("doc_id" => "123456789")
          expect(payload).not_to have_key("verification_range")
        end
      end

      context "NH income" do
        let(:launch_params) { super().merge(client_agency_id: "nh_dhhs", invitation_type: "income") }

        it "includes names, case number, and date of birth" do
          launch
          expect(arguments).to include("http://localhost/api/v1/invitations")
          expect(payload.fetch("agency_partner_metadata")).to eq("first_name" => "Lynette", "last_name" => "Oyola", "case_number" => "123456789", "date_of_birth" => "1988-10-24")
        end
      end

      context "NH community engagement, which is not in use" do
        let(:launch_params) { super().merge(client_agency_id: "nh_dhhs", invitation_type: "community_engagement") }

        it "previews the default CE metadata for testing" do
          launch
          expect(response).to have_http_status(:ok)
          expect(arguments).to include("http://localhost/api/v2/community-engagement/invitations")
          expect(payload.fetch("agency_partner_metadata")).to eq("first_name" => "Lynette", "last_name" => "Oyola", "individual_id" => "123456789", "date_of_birth" => "1988-10-24")
        end
      end

      context "behind an HTTPS proxy" do
        before do
          request.headers["X-Forwarded-Proto"] = "https"
          request.headers["X-Forwarded-Host"] = "preview.example.com"
        end

        it "uses the current preview origin" do
          launch
          expect(arguments).to include("https://preview.example.com/api/v2/employment/invitations")
        end
      end

      context "generic income" do
        let(:launch_params) { super().merge(invitation_type: "generic_income") }

        it "does not offer a cURL command" do
          launch
          expect(response).to have_http_status(:unprocessable_content)
          expect(response.parsed_body).to eq("error" => I18n.t("launcher.errors.curl_tokenized_only"))
        end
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
      let(:launch_params) { { client_agency_id: "la_ldh", invitation_type: "generic_income", indexing: { first_name: "Ignored" } } }

      it "returns a generic URL without creating records" do
        expect { launch }.not_to change { [ CbvApplicant.count, CbvFlowInvitation.count, ActivityFlowInvitation.count, User.count ] }
        expect(response.parsed_body.fetch("url")).to include("/cbv/links/la_ldh")
      end
    end

    context "NH employment, which is not in use" do
      let(:launch_params) { super().merge(client_agency_id: "nh_dhhs") }

      it "creates an employment invitation using the default metadata for testing" do
        expect { launch }.to change(ActivityFlowInvitation, :count).by(1)
        expect(response).to have_http_status(:ok)
        expect(invitation).to be_employment_focused
        expect(invitation.cbv_applicant).to have_attributes(client_agency_id: "nh_dhhs", first_name: "Lynette", last_name: "Oyola", individual_id: "123456789", date_of_birth: nil)
      end
    end

    context "NH unpaid-only, which is not in use" do
      let(:launch_params) { super().merge(client_agency_id: "nh_dhhs", invitation_type: "unpaid_work") }

      it "creates an unpaid-only invitation with date of birth for testing" do
        launch
        expect(response).to have_http_status(:ok)
        expect(invitation).to be_unpaid_work_only
        expect(invitation.cbv_applicant).to have_attributes(client_agency_id: "nh_dhhs", first_name: "Lynette", last_name: "Oyola", individual_id: "123456789", date_of_birth: Date.new(1988, 10, 24))
      end
    end

    context "LA community engagement, which is not in use" do
      let(:launch_params) { super().merge(invitation_type: "community_engagement") }

      it "creates a full CE invitation with the default metadata for testing" do
        launch
        expect(response).to have_http_status(:ok)
        expect(invitation).not_to be_employment_focused
        expect(invitation).not_to be_unpaid_work_only
        expect(invitation.cbv_applicant).to have_attributes(client_agency_id: "la_ldh", first_name: "Lynette", last_name: "Oyola", individual_id: "123456789", date_of_birth: Date.new(1988, 10, 24))
      end
    end

    context "NH generic income, which is not in use" do
      let(:launch_params) { { client_agency_id: "nh_dhhs", invitation_type: "generic_income" } }

      it "returns the generic URL for testing" do
        expect { launch }.not_to change(CbvFlowInvitation, :count)
        expect(response).to have_http_status(:ok)
        expect(response.parsed_body.fetch("url")).to include("/cbv/links/nh_dhhs")
      end
    end

    context "unknown invitation type" do
      let(:launch_params) { super().merge(invitation_type: "unknown") }

      it "rejects it without creating an invitation" do
        expect { launch }.not_to change(CbvFlowInvitation, :count)
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    context "unknown agency" do
      let(:launch_params) { super().merge(client_agency_id: "unknown") }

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

    context "API reporting window" do
      let(:launch_params) { super().merge(verification_range: "last_12_complete_months") }

      it "passes the selected API value and starts a twelve-month report" do
        launch
        expect(response).to have_http_status(:ok)
        expect(invitation.verification_range).to eq("last_12_complete_months")
        expect(invitation.development_overrides).to eq({})
        expect(ActivityFlow.create_from_invitation(invitation, "device").reporting_window_months).to eq(12)
      end
    end

    context "custom reporting window" do
      let(:launch_params) { super().merge(verification_range: "custom", overrides: custom_overrides) }
      let(:custom_overrides) do
        { reporting_window_months: "6", renewal_required_months: "4", reporting_window_start: "2026-05-15", session_timeout_minutes: "5" }
      end

      it "creates a flow using the custom window, required months, and start month" do
        launch
        expect(response).to have_http_status(:ok)
        expect(invitation.development_overrides).to eq(custom_overrides.stringify_keys)
        flow = ActivityFlow.create_from_invitation(invitation, "device")
        expect(flow).to have_attributes(reporting_window_months: 6, required_month_count: 4)
        expect(flow.reporting_window_range).to eq(Date.new(2026, 5, 1)..Date.new(2026, 10, 31))
      end

      context "cURL preview" do
        let(:launch_params) { super().merge(output: "curl") }

        it "uses a valid API range and includes all custom overrides" do
          launch
          arguments = Shellwords.split(response.parsed_body.fetch("curl"))
          expect(JSON.parse(arguments.last)).to include(
            "verification_range" => "last_complete_month",
            "development_overrides" => custom_overrides.stringify_keys
          )
        end
      end

      context "when a preset is selected instead" do
        let(:launch_params) { super().merge(verification_range: "last_12_complete_months") }

        it "ignores custom reporting fields and uses the preset" do
          launch
          expect(response).to have_http_status(:ok)
          expect(invitation.development_overrides).to eq("session_timeout_minutes" => "5")
          flow = ActivityFlow.create_from_invitation(invitation, "device")
          expect(flow).to have_attributes(reporting_window_months: 12, required_month_count: 1)
          expect(flow.created_at).to be_within(5.seconds).of(Time.current)
        end
      end

      context "income invitations" do
        let(:launch_params) { super().merge(invitation_type: "income") }

        it "ignores custom reporting fields unsupported by income" do
          launch
          expect(response).to have_http_status(:ok)
          expect(CbvFlowInvitation.last.development_overrides).to eq("session_timeout_minutes" => "5")
        end
      end

      context "with more required months than window months" do
        let(:custom_overrides) { super().merge(renewal_required_months: "7") }

        it "returns the API validation error without creating invitations" do
          expect { launch }.not_to change(CbvFlowInvitation, :count)
          expect(response).to have_http_status(:unprocessable_content)
          expect(response.parsed_body.fetch("errors")).to include(a_hash_including("field" => "development_overrides.renewal_required_months"))
        end
      end

      context "with an invalid start date" do
        let(:custom_overrides) { super().merge(reporting_window_start: "2026-02-30") }

        it "returns the API validation error without creating invitations" do
          expect { launch }.not_to change(CbvFlowInvitation, :count)
          expect(response).to have_http_status(:unprocessable_content)
          expect(response.parsed_body.fetch("errors")).to include(a_hash_including("field" => "development_overrides.reporting_window_start"))
        end
      end
    end

    context "session settings" do
      let(:launch_params) do
        super().merge(overrides: { session_timeout_minutes: "5", reporting_window: "renewal", reporting_window_months: "6", reporting_window_start: "2026-06-01", renewal_required_months: "4" })
      end

      it "sends only the timeout override and uses the API reporting window" do
        launch
        expect(response).to have_http_status(:ok)
        expect(invitation.development_overrides).to eq("session_timeout_minutes" => "5")
        flow = ActivityFlow.create_from_invitation(invitation, "device")
        expect(flow).to have_attributes(reporting_window_type: "application", reporting_window_months: 1)
      end
    end

    context "immediate expiration" do
      let(:launch_params) { super().merge(overrides: { expire_immediately: "true" }) }

      it "creates expired employment and income invitations through the v2 API" do
        launch
        expect(response).to have_http_status(:ok)
        expect(invitation).to be_expired
        expect(CbvFlowInvitation.last).to be_expired
      end

      context "income" do
        let(:launch_params) { super().merge(invitation_type: "income") }

        it "creates an expired invitation through the v1 API" do
          launch
          expect(response).to have_http_status(:ok)
          expect(CbvFlowInvitation.last).to be_expired
        end
      end

      context "cURL preview" do
        let(:launch_params) { super().merge(output: "curl") }

        it "includes the expiration override" do
          launch
          arguments = Shellwords.split(response.parsed_body.fetch("curl"))
          expect(JSON.parse(arguments.last).fetch("development_overrides")).to eq("expire_immediately" => "true")
        end
      end
    end

    context "invalid API reporting window" do
      let(:launch_params) { super().merge(verification_range: "last_6_complete_months") }

      it "returns API validation errors instead of a link" do
        launch
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.fetch("errors")).to include(a_hash_including("field" => "verification_range"))
      end
    end

    context "invalid session settings" do
      let(:launch_params) { super().merge(overrides: { session_timeout_minutes: "0" }) }

      it "returns the API validation error without creating an invitation" do
        expect { launch }.not_to change(CbvFlowInvitation, :count)
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.fetch("errors").first.fetch("field")).to eq("development_overrides.session_timeout_minutes")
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
