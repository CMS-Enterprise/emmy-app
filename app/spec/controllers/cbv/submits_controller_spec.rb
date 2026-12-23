require "rails_helper"

RSpec.describe Cbv::SubmitsController do
  include PinwheelApiHelper
  include ArgyleApiHelper

  let(:current_time) { Date.parse('2024-06-18') }
  let(:sandbox_user) { create(:user, email: "test@test.com", client_agency_id: 'sandbox') }

  around do |ex|
    Timecop.freeze(&ex)
  end

  describe "#show" do
    context "when using pinwheel" do
      let(:supported_jobs) { %w[income paystubs employment identity] }
      let(:errored_jobs) { [] }
      let(:cbv_applicant) { create(:cbv_applicant, created_at: current_time, case_number: "ABC1234") }
      let(:pinwheel_report) { build(:pinwheel_report, :with_pinwheel_account) }
      let(:masked_ssn) { "XXX-XX-0000" }

      let(:cbv_flow) do
        create(:cbv_flow,
               :invited,
               :with_pinwheel_account,
               :completed,
               with_errored_jobs: errored_jobs,
               created_at: current_time,
               supported_jobs: supported_jobs,
               cbv_applicant: cbv_applicant
        )
      end

      before do
        cbv_applicant.update(snap_application_date: current_time)
        cbv_flow.payroll_accounts.first.update(aggregator_account_id: "03e29160-f7e7-4a28-b2d8-813640e030d3")
        pinwheel_report.identities.sole.ssn = masked_ssn

        session[:flow_id] = cbv_flow.id
        allow(pinwheel_report).to receive(:fetch).and_return(true)
        allow(Aggregators::AggregatorReports::PinwheelReport).to receive(:new).and_return(pinwheel_report)
      end

      context "when rendering views" do
        render_views

        let(:pdf_text) { extract_pdf_text(response) }

        context "with incomplete cbv_flow" do
          let(:invitation) { create(:cbv_flow_invitation) }
          let(:cbv_flow) do
            create(:cbv_flow,
                   :invited,
                   :with_pinwheel_account,
                   cbv_flow_invitation: invitation,
                   with_errored_jobs: errored_jobs,
                   created_at: current_time,
                   supported_jobs: supported_jobs,
                   cbv_applicant: cbv_applicant
            )
          end

          it "renders properly" do
            get :show
            expect(controller.send(:has_consent)).to be_falsey
            expect(Capybara.string(response.body)).to have_selector("h2", text: I18n.t("cbv.submits.show.legal_header"))
            expect(response).to be_successful
            expect(Capybara.string(response.body)).to have_no_selector("[data-error-summary-defer-focus-value='true']")
          end

          context "after submitting without consent" do
            before do
              patch :update
              get :show
            end

            it "renders an inline error associated with the consent checkbox" do
              rendered = Capybara.string(response.body)

              expect(rendered).to have_selector(".usa-checkbox > .usa-error-message", text: I18n.t("cbv.submits.update.consent_to_authorize_warning"))
              expect(rendered).to have_selector("#cbv_flow_consent_to_authorized_use[aria-invalid='true'][aria-describedby='cbv_flow_consent_to_authorized_use_error']")
              expect(rendered).to have_no_selector(".usa-alert--error")
            end

            it "opts the tokenized Income consent form into deferred focus" do
              expect(Capybara.string(response.body)).to have_selector("form[data-controller='error-summary'][data-error-summary-defer-focus-value='true'] #cbv_flow_consent_to_authorized_use[aria-invalid='true']")
            end
          end

          context "after submitting without consent or an invitation" do
            let(:invitation) { nil }

            before do
              patch :update
              get :show
            end

            it "keeps the existing focus timing" do
              expect(Capybara.string(response.body)).to have_no_selector("[data-error-summary-defer-focus-value='true']")
            end
          end
        end

        context "with W-2 payment tables", :skip_pdf_accessibility_export do
          let(:document) { Capybara.string(response.body) }
          let(:highlighted_labels) { document.all("tr.cbv-row-highlight th").map { |cell| cell.text.squish } }
          let(:payment_labels) do
            I18n.t(%w[pay_date_prompt pay_gross number_of_hours_worked], scope: "cbv.payment_details.show")
          end

          before { allow(PdfRenderer).to receive(:render) { |html, **| html } }

          it "highlights pay date, gross pay and hours for each payment in the client report" do
            get :show, format: :pdf

            expect(document).to have_selector("table.income-report-payments thead th",
              text: I18n.t("cbv.submits.show.pdf.shared.pay_information"), count: pinwheel_report.paystubs.size)
            expect(highlighted_labels).to eq(payment_labels * pinwheel_report.paystubs.size)
          end

          it "highlights the same payment fields in the caseworker report" do
            get :show, format: :pdf, params: { is_caseworker: "true" }

            expect(highlighted_labels).to eq(payment_labels * pinwheel_report.paystubs.size)
          end
        end

        context "when only paystubs are supported" do
          let(:supported_jobs) { %w[paystubs] }

          it "renders pdf properly" do
            get :show, format: :pdf
            expect(response).to be_successful
            expect(response.header['Content-Type']).to include 'pdf'
          end
        end

        context "when a supported job errors" do
          let(:supported_jobs) { %w[income paystubs employment] }
          let(:errored_jobs) { [ "employment" ] }

          it "renders pdf properly" do
            get :show, format: :pdf
            expect(response).to be_successful
            expect(response.header['Content-Type']).to include 'pdf'
          end
        end

        context "when multiple accounts, one errored one good" do
          let(:supported_jobs) { %w[income paystubs employment] }
          let(:errored_jobs) { [ "employment" ] }

          it "renders a pdf" do
            create(:payroll_account, :pinwheel_fully_synced, flow: cbv_flow, aggregator_account_id: "account1")
            expect(response).to be_successful
          end
        end

        context "with sandbox client agency" do
          context "when a household member reuses an active invitation after retention runs" do
            let(:cbv_applicant) do
              create(
                :cbv_applicant,
                created_at: current_time,
                first_name: "Taylor",
                last_name: "Household",
                case_number: "ABC1234"
              )
            end
            let(:cbv_flow_invitation) do
              create(
                :cbv_flow_invitation,
                cbv_applicant: cbv_applicant,
                expires_at: 1.day.from_now
              )
            end
            let!(:previous_family_member_flow) do
              CbvFlow.create_from_invitation(cbv_flow_invitation, "previous_family_member_device")
            end
            let(:cbv_flow) do
              create(:cbv_flow,
                     :with_pinwheel_account,
                     :completed,
                     with_errored_jobs: errored_jobs,
                     created_at: current_time,
                     supported_jobs: supported_jobs,
                     cbv_applicant: cbv_applicant,
                     cbv_flow_invitation: cbv_flow_invitation
              )
            end

            before do
              stale_flow = create(:cbv_flow, cbv_applicant: cbv_applicant, cbv_flow_invitation: nil)
              stale_flow.update_columns(created_at: 8.days.ago, updated_at: 8.days.ago)

              DataRetentionService.new.redact_incomplete_cbv_flows
            end

            it "includes non-redacted applicant information in the submitted report" do
              expect(previous_family_member_flow.cbv_flow_invitation).to eq(cbv_flow_invitation)

              get :show, format: :pdf, params: {
                is_caseworker: "true"
              }

              expect(response).to be_successful

              expect(pdf_text).to include("Taylor")
              expect(pdf_text).to include("Household")
            end
          end

          context "with a submitted report" do
            before do
              cbv_flow.update!(
                confirmation_code: "SANDBOX123",
                consented_to_authorized_use_at: Time.zone.parse("2024-06-18 15:37:38 UTC")
              )
            end

            def expect_client_and_report_details
              start_date = I18n.l(pinwheel_report.from_date.to_date, format: :long)
              end_date = I18n.l(pinwheel_report.to_date.to_date, format: :long)

              expect(response).to be_successful
              expect(response.media_type).to eq("application/pdf")
              expect(pdf_text).to include("First name", "Middle name", "Last name", "Case number")
              expect(pdf_text).to include("Report details", "Confirmation code SANDBOX123", "Employment and Payment details")
              expect(pdf_text).to include("Employment status")
              expect(pdf_text).to include("Date the income report was created June 18, 2024")
              expect(pdf_text).to include("Date range for the income report #{start_date} to #{end_date}")
            end

            it "includes the masked SSN and consent timestamp in the caseworker PDF" do
              get :show, format: :pdf, params: { is_caseworker: "true" }

              expect_client_and_report_details
              expect(pdf_text).to include("SSN #{masked_ssn}", "Agreement Consent Timestamp #{cbv_flow.consented_to_authorized_use_at}")
            end

            it "omits the masked SSN and consent timestamp from the client PDF" do
              get :show, format: :pdf

              expect_client_and_report_details
              expect(pdf_text).not_to include("SSN", masked_ssn)
              expect(pdf_text).not_to include("Agreement Consent Timestamp", cbv_flow.consented_to_authorized_use_at.to_s)
            end
          end
        end

        context "with la_ldh client agency" do
          before do
            cbv_flow.cbv_applicant.update!(client_agency_id: "la_ldh")
          end

          context "when rendering for a caseworker" do
            it "includes the SSN with the client's Medicaid information" do
              get :show, format: :pdf, params: {
                is_caseworker: "true"
              }

              expect(pdf_text).to include("Client-provided information")
              expect(pdf_text).to include("Medicaid case number")
              expect(pdf_text).to include("Date of birth")
              expect(pdf_text).to include("SSN #{masked_ssn}")
            end
          end

          context "when rendering for a client" do
            it "shows the client's Medicaid information without the SSN" do
              get :show, format: :pdf

              expect(pdf_text).to include("Client-provided information")
              expect(pdf_text).to include("Medicaid case number")
              expect(pdf_text).to include("Date of birth")
              expect(pdf_text).not_to include("SSN", masked_ssn)
            end
          end

          context "with a document ID" do
            before { cbv_flow.cbv_applicant.update!(doc_id: "34243") }

            it "shows the document ID once in the caseworker PDF" do
              get :show, format: :pdf, params: { is_caseworker: "true" }

              expect(pdf_text).not_to include("Super One Html")
              expect(pdf_text.scan("Doc ID").size).to eq(1)
              expect(pdf_text).to include("Doc ID 34243")
            end

            it "omits the document ID from the client PDF" do
              get :show, format: :pdf

              expect(pdf_text).not_to include("Super One Html")
              expect(pdf_text).not_to include("Doc ID", "34243")
            end
          end
        end
      end

      context "when legal agreement not checked" do
        before do
          cbv_flow.update(consented_to_authorized_use_at: nil)
        end

        it "does not allow access to pdf" do
          get :show, format: :pdf
          expect(response).to redirect_to(cbv_flow_submit_path)
        end
      end

      context "when legal agreement checked" do
        before do
          cbv_flow.update(consented_to_authorized_use_at: Time.now)
        end

        it "hides legal agreement if already checked" do
          get :show

          expect(response.body).not_to include("Legal Agreement")
        end
      end

      context "for a completed CbvFlow" do
        before do
          cbv_flow.update(confirmation_code: "ABC123")
        end

        it "redirects the user to the success page if the user goes back to the page" do
          get :show
          expect(response).to redirect_to(cbv_flow_success_path)
        end
      end
    end

    context "when using argyle" do
      context "for Bob (a gig worker)" do
        let(:cbv_applicant) { create(:cbv_applicant, created_at: current_time, case_number: "ABC1234") }
        let(:account_id) { "019571bc-2f60-3955-d972-dbadfe0913a8" }
        let(:supported_jobs) { %w[accounts identity paystubs employment] }
        let(:errored_jobs) { [] }
        let(:cbv_flow) do
          create(:cbv_flow,
                 :completed,
                 :invited,
                 created_at: current_time,
                 cbv_applicant: cbv_applicant
          )
        end
        let!(:payroll_account) do
          create(
            :payroll_account,
            :argyle_fully_synced,
            with_errored_jobs: errored_jobs,
            flow: cbv_flow,
            aggregator_account_id: account_id,
            supported_jobs: supported_jobs,
            )
        end

        before do
          session[:flow_id] = cbv_flow.id
          argyle_stub_request_identities_response("bob")
          argyle_stub_request_paystubs_response("bob")
          argyle_stub_request_gigs_response("bob")
          argyle_stub_request_account_response("bob")
        end

        render_views

        it "renders properly" do
          get :show, format: :pdf
          pdf_text = extract_pdf_text(response)

          expect(response).to be_successful
          expect(pdf_text).not_to include("Pay Date")
          expect(pdf_text).not_to include("Gross pay YTD")
          expect(pdf_text).not_to include("Pay period")
          expect(pdf_text).not_to include("Payments after taxes and deductions (net)")
          expect(pdf_text).not_to include("Deduction")
          expect(pdf_text).not_to include("Base Pay")
        end
      end

      context "for Tim (a gig worker with two gigs)" do
        let(:cbv_applicant) { create(:cbv_applicant, created_at: current_time, case_number: "ABC1234") }
        let(:account_id) { "019571bc-2f60-3955-d972-dbadfe0913a8" }
        let(:account_id_2) { "22222222-2222-2222-2222-222222222222" }
        let(:supported_jobs) { %w[accounts identity paystubs employment] }
        let(:errored_jobs) { [] }
        let(:cbv_flow) do
          create(:cbv_flow,
                 :completed,
                 :invited,
                 created_at: current_time,
                 cbv_applicant: cbv_applicant
          )
        end
        let!(:payroll_account_1) do
          create(
            :payroll_account,
            :argyle_fully_synced,
            with_errored_jobs: errored_jobs,
            flow: cbv_flow,
            aggregator_account_id: account_id,
            supported_jobs: supported_jobs,
            )
        end
        let!(:payroll_account_2) do
          create(
            :payroll_account,
            :argyle_fully_synced,
            with_errored_jobs: errored_jobs,
            flow: cbv_flow,
            aggregator_account_id: account_id_2,
            supported_jobs: supported_jobs,
            )
        end

        before do
          session[:flow_id] = cbv_flow.id
          argyle_stub_request_identities_response("tim")
          argyle_stub_request_paystubs_response("tim")
          argyle_stub_request_gigs_response("tim")
          argyle_stub_request_account_response("tim")
        end

        render_views

        it "renders both employers but only renders the footnote once" do
          get :show, format: :pdf
          pdf_text = extract_pdf_text(response)
          expect(response).to be_successful
          expect(pdf_text).to include("Employer 1")
          expect(pdf_text).to include("Employer 2")
          expect(pdf_text.scan("What does this information mean?").size).to eq(1)
        end
      end

      context "for Sarah (a w2 worker)" do
        let(:cbv_applicant) { create(:cbv_applicant, created_at: current_time, case_number: "ABC1234") }
        let(:account_id) { "01956d5f-cb8d-af2f-9232-38bce8531f58" }
        let(:supported_jobs) { %w[accounts identity paystubs employment income] }
        let(:errored_jobs) { [] }
        let(:cbv_flow) do
          create(:cbv_flow,
                 :completed,
                 :invited,
                 created_at: current_time,
                 cbv_applicant: cbv_applicant
          )
        end
        let!(:payroll_account) do
          create(
            :payroll_account,
            :argyle_fully_synced,
            with_errored_jobs: errored_jobs,
            flow: cbv_flow,
            aggregator_account_id: account_id,
            supported_jobs: supported_jobs,
            )
        end

        before do
          session[:flow_id] = cbv_flow.id
          argyle_stub_request_identities_response("sarah")
          argyle_stub_request_paystubs_response("sarah")
          argyle_stub_request_gigs_response("sarah")
          argyle_stub_request_account_response("sarah")
          Timecop.freeze(Time.local(2025, 04, 1, 0, 0))
        end

        render_views

        it "renders properly" do
          get :show, format: :pdf
          pdf_text = extract_pdf_text(response)

          expect(response).to be_successful
          expect(pdf_text).to include("Pay date")
          expect(pdf_text).to include("Gross pay YTD")
          expect(pdf_text).to include("Pay period")
          expect(pdf_text).to include("Payment after taxes and deductions (net)")
          expect(pdf_text).to include("Deduction")
          expect(pdf_text).to include("Base Pay")
          expect(pdf_text).to include("Base $1,518.97")
          expect(pdf_text).to include("Base $1,358.08")
          expect(pdf_text).to include("Commission $272.93")
          expect(pdf_text).not_to include("Commission N/A")
          expect(pdf_text).not_to include("Gross pay line item:")
          expect(pdf_text).to match(/Payment before taxes \(gross\)\s+\$1,631\.01\s+Base\s+\$1,358\.08\s+Commission\s+\$272\.93\s+Number of hours worked/)

          expect(pdf_text).to include("$23.16 Hourly")
          expect(pdf_text).not_to include("Nil")
        end
      end

      context "for Kim (a w2 worker with two w2s)" do
        let(:cbv_applicant) { create(:cbv_applicant, created_at: current_time, case_number: "ABC1234") }
        let(:account_id) { "01956d5f-cb8d-af2f-9232-38bce8531f58" }
        let(:account_id_2) { "22222222-2222-2222-2222-222222222222" }
        let(:supported_jobs) { %w[accounts identity paystubs employment income] }
        let(:errored_jobs) { [] }
        let(:cbv_flow) do
          create(:cbv_flow,
                 :completed,
                 :invited,
                 created_at: current_time,
                 cbv_applicant: cbv_applicant
          )
        end
        let!(:payroll_account) do
          create(
            :payroll_account,
            :argyle_fully_synced,
            with_errored_jobs: errored_jobs,
            flow: cbv_flow,
            aggregator_account_id: account_id,
            supported_jobs: supported_jobs,
            )
        end
        let!(:payroll_account_2) do
          create(
            :payroll_account,
            :argyle_fully_synced,
            with_errored_jobs: errored_jobs,
            flow: cbv_flow,
            aggregator_account_id: account_id_2,
            supported_jobs: supported_jobs,
            )
        end

        before do
          session[:flow_id] = cbv_flow.id
          argyle_stub_request_identities_response("kim")
          argyle_stub_request_paystubs_response("kim")
          argyle_stub_request_gigs_response("kim")
          argyle_stub_request_account_response("kim")
          Timecop.freeze(Time.local(2025, 04, 1, 0, 0))
        end

        render_views

        it "renders both employers but only renders the footnote once" do
          get :show, format: :pdf
          pdf_text = extract_pdf_text(response)
          expect(response).to be_successful
          expect(pdf_text).to include("Employer 1")
          expect(pdf_text).to include("Employer 2")
          expect(pdf_text.scan("What does this information mean?").size).to eq(1)
        end
      end
    end
  end

  describe "#update" do
    let(:supported_jobs) { %w[income paystubs employment identity] }
    let(:errored_jobs) { [] }
    let(:cbv_applicant) { create(:cbv_applicant, created_at: current_time, case_number: "ABC1234") }
    let(:pinwheel_report) { build(:pinwheel_report, :with_pinwheel_account) }

    let(:cbv_flow) do
      create(:cbv_flow,
             :invited,
             :with_pinwheel_account,
             with_errored_jobs: errored_jobs,
             created_at: current_time,
             supported_jobs: supported_jobs,
             cbv_applicant: cbv_applicant
      )
    end

    before do
      cbv_applicant.update(snap_application_date: current_time)
      cbv_flow.payroll_accounts.first.update(aggregator_account_id: "03e29160-f7e7-4a28-b2d8-813640e030d3")

      session[:flow_id] = cbv_flow.id
      sign_in sandbox_user
      pinwheel_stub_request_end_user_accounts_response
      pinwheel_stub_request_end_user_paystubs_response
      pinwheel_stub_request_employment_info_response
      pinwheel_stub_request_income_metadata_response
      pinwheel_stub_request_identity_response
      allow(Aggregators::AggregatorReports::PinwheelReport).to receive(:new).and_return(pinwheel_report)
    end

    context "without consent" do
      it "redirects back with a consent error" do
        expect(CaseWorkerTransmitterJob).not_to receive(:perform_later)
        patch :update
        expect(response).to redirect_to(cbv_flow_submit_path)
        expect(flash[:consent_error]).to eq(I18n.t("cbv.submits.update.consent_to_authorize_warning"))
      end
    end

    context "with consent" do
      it "queues a job and redirects to success screen" do
        expect(CaseWorkerTransmitterJob).to receive(:perform_later).with(cbv_flow.id)
        patch :update, params: { cbv_flow: { consent_to_authorized_use: "1" } }
        expect(response).to redirect_to({ controller: :successes, action: :show })
      end
    end

    it "generates a confirmation code" do
      expect(cbv_flow.confirmation_code).to be_nil

      patch :update, params: { cbv_flow: { consent_to_authorized_use: "1" } }

      expect(cbv_flow.reload.confirmation_code).to be_present
      expect(cbv_flow.confirmation_code).to start_with(cbv_flow.cbv_applicant.client_agency_id.gsub("_", "").upcase)
    end

    it "removes underscores from the agency name in the confirmation code" do
      cbv_flow.cbv_applicant.update!(client_agency_id: "la_ldh")
      expect(cbv_flow.confirmation_code).to be_nil

      patch :update, params: { cbv_flow: { consent_to_authorized_use: "1" } }

      expect(cbv_flow.reload.confirmation_code).to start_with("LALDH")
    end

    it "does not overwrite an existing confirmation code" do
      existing_code = "SANDBOX123"
      cbv_flow.update(confirmation_code: existing_code)

      patch :update, params: { cbv_flow: { consent_to_authorized_use: "1" } }

      expect(cbv_flow.reload.confirmation_code).to eq(existing_code)
    end
  end
end
