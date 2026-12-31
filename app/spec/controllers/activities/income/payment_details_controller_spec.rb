require "rails_helper"

RSpec.describe Activities::Income::PaymentDetailsController do
  include PinwheelApiHelper
  include ArgyleApiHelper

  include_context "activity_hub"

  describe "#show" do
    render_views

    let(:account_id) { "03e29160-f7e7-4a28-b2d8-813640e030d3" }
    let(:flow) { create(:activity_flow) }
    let(:questions_key) { "activities.income.payment_details.common_questions" }

    before do
      session[:flow_id] = flow.id
      session[:flow_type] = :activity
    end

    context "for a Pinwheel account" do
      let!(:payroll_account) do
        create(
          :payroll_account,
          :pinwheel_fully_synced,
          flow: flow,
          aggregator_account_id: account_id,
        )
      end

      before do
        pinwheel_stub_request_identity_response
        pinwheel_stub_request_end_user_accounts_response
        pinwheel_stub_request_end_user_account_response
        pinwheel_stub_request_platform_response
        pinwheel_stub_request_income_metadata_response
        pinwheel_stub_request_employment_info_response
        pinwheel_stub_request_end_user_paystubs_response
      end

      it_behaves_like "an activity header controlled by employment focus", :flow, -> { get :show, params: { user: { account_id: account_id } } }


      it "renders properly" do
        get :show, params: { user: { account_id: account_id } }

        expect(response).to be_successful
        page = Capybara.string(response.body)
        expect(page).to have_css("h2", text: I18n.t("shared.table_headers.employer_information"))
        expect(response.body).to include(I18n.t("components.report.monthly_summary_table.activity.community_engagement_hours"))
        expect(response.body).to include(I18n.t("components.report.monthly_summary_table.activity.payment_information"))
      end

      context "for an employment_focused activity" do
        before { flow.update!(employment_focused: true) }

        it "renders the employment-focused tables before additional comments" do
          flow.update!(reporting_window_months: 3)

          get :show, params: { user: { account_id: account_id } }

          page = Capybara.string(response.body)
          headings = page.all("h2").map(&:text)
          expect(headings.first(3)).to eq([ "Employment information", "Monthly details", "Have anything else to share?" ])
          expect(page).to have_selector("table", count: 2)
          expect(page).to have_text("Compensation amount")

          monthly_table = page.find(:table, "Monthly details")
          expected_months = flow.reporting_months.map { |month| I18n.l(month, format: :month_year) }
          expect(monthly_table.all("tbody th").map(&:text)).to eq(expected_months)
          expect(monthly_table).to have_text("Hours worked")

          expect(page).to have_field("payroll_account_additional_information")
          expect(page).to have_no_text("Community engagement hours")
          expect(page).to have_no_selector("h2", text: I18n.t("activities.common_questions.heading"))
        end

        it "shows the hint above the comments field for Employment-focused flows" do
          get :show, params: { user: { account_id: account_id } }

          rendered = Capybara.string(response.body)
          expect(rendered).to have_selector("h2", text: "Have anything else to share?", exact_text: true)
          expect(rendered).to have_field("Additional comments (optional)")
          expect(rendered).to have_selector('p#employment-additional-information-hint',
            text: I18n.t("activities.employment.additional_comments_description", agency_name: I18n.t("shared.agency_full_name.sandbox")))
          expect(rendered).to have_selector('p#employment-additional-information-hint + label.text-bold + textarea[aria-describedby="employment-additional-information-hint"]')
        end

        it "omits the community engagement report description for a single month" do
          flow.update!(reporting_window_months: 1)
          get :show, params: { user: { account_id: account_id } }

          page = Capybara.string(response.body)
          expect(page).to have_text("Please review your information.")
          expect(page).to have_no_text("This will be included in your community engagement report.")
        end

        it "omits the community engagement report description for multiple months" do
          flow.update!(reporting_window_months: 3)
          get :show, params: { user: { account_id: account_id } }

          page = Capybara.string(response.body)
          expect(page).to have_text("Please review your information.")
          expect(page).to have_no_text("This will be included in your community engagement report.")
        end

        context "with a tokenized link" do
          before do
            flow.update!(activity_flow_invitation: create(:activity_flow_invitation, employment_focused: true))
            get :show, params: { user: { account_id: account_id } }
          end

          it "shows the W-2 definitions and agency guidance" do
            rendered = Capybara.string(response.body)
            expect(rendered).to have_selector('button[data-page="employment_payment_details"][data-section-identifier="monthly_details"][aria-expanded="false"]',
              text: I18n.t("#{questions_key}.monthly_details.title"))
            expect(rendered).to have_selector("ul li", text: I18n.t("#{questions_key}.monthly_details.gross_income"))
            expect(rendered).to have_selector("ul li", text: I18n.t("#{questions_key}.monthly_details.number_of_paychecks"))
            expect(rendered).to have_text(I18n.t("#{questions_key}.incorrect_payroll_information.body",
              agency_name: I18n.t("shared.agency_full_name.sandbox")))
          end
        end
      end

      context "for a standard CE activity" do
        before { flow.update!(employment_focused: false) }

        it "omits the Employment-focused comments hint" do
          get :show, params: { user: { account_id: account_id } }

          expect(Capybara.string(response.body)).to have_no_text(I18n.t("activities.employment.additional_comments_description", agency_name: I18n.t("shared.agency_full_name.sandbox")))
        end

        it "includes the community engagement report description for a single month" do
          flow.update!(reporting_window_months: 1)
          get :show, params: { user: { account_id: account_id } }

          page = Capybara.string(response.body)
          expect(page).to have_text("Please review your information.")
          expect(page).to have_text("This will be included in your community engagement report.")
        end

        it "shows the community engagement description without the employment-focused heading for multiple months" do
          flow.update!(reporting_window_months: 3)
          get :show, params: { user: { account_id: account_id } }

          page = Capybara.string(response.body)
          expect(page).to have_text("Please review your information.")
          expect(page).to have_text("This will be included in your community engagement report.")
          expect(page).to have_no_selector("h2", text: "Employment information", exact_text: true)
        end
      end

      it "renders the activity flow header with exit button and back link" do
        get :show, params: { user: { account_id: account_id } }

        expect(response.body).to include(I18n.t("activities.employment.title_singular"))
        expect(response.body).to include("exit-confirmation-modal")
        expect(response.body).to include("back-nav")
      end


      context "with multiple selected employments" do
        let(:first_emp_id) { "a3e3a4ff-ff5f-4b7c-b347-3e497a729aac" }
        let(:second_emp_id) { "another-employment-id" }

        before do
          ActivityFlowEmploymentSummary.create!(activity_flow: flow, payroll_account: payroll_account, employment_id: first_emp_id, selected: true)
          ActivityFlowEmploymentSummary.create!(activity_flow: flow, payroll_account: payroll_account, employment_id: second_emp_id, selected: true)
          # Mock the aggregator report to return two reports
          income1 = double(pay_frequency: "bi-weekly", compensation_unit: "hourly", compensation_amount: 2000)
          income2 = double(pay_frequency: "monthly", compensation_unit: "salary", compensation_amount: 5000)
          report1 = Aggregators::AggregatorReports::AggregatorReport::AccountReportStruct.new(
            nil, income1,
            double(
              employer_name: "Acme",
              status: "employed",
              employment_type: :w2,
              start_date: "2020-01-01",
              termination_date: nil,
              employer_phone_number: "555-1234",
              employer_address: "123 Main St"
            ),
            [], [], first_emp_id
          )
          report2 = Aggregators::AggregatorReports::AggregatorReport::AccountReportStruct.new(
            nil, income2,
            double(
              employer_name: "Globex",
              status: "employed",
              employment_type: :w2,
              start_date: "2020-01-01",
              termination_date: nil,
              employer_phone_number: "555-5678",
              employer_address: "456 Oak Ave"
            ),
            [], [], second_emp_id
          )
          allow_any_instance_of(Aggregators::AggregatorReports::PinwheelReport).to receive(:find_account_reports).with(account_id).and_return([ report1, report2 ])
        end

        it "redirects to the first employment when multiple are selected and no current_employment_id is provided" do
          get :show, params: { user: { account_id: account_id } }

          expect(response).to redirect_to(activities_flow_income_payment_details_path(current_employment_id: first_emp_id, user: { account_id: account_id }))
        end

        it "shows only the current employment and a form that redirects to the next one when current_employment_id is provided" do
          get :show, params: { user: { account_id: account_id }, current_employment_id: first_emp_id }

          expect(assigns(:payroll_account_reports).length).to eq(1)
          expect(assigns(:next_employment_id)).to eq(second_emp_id)

          page = Capybara.string(response.body)
          expect(page).to have_text("Job 1 of 2")

          expect(page).to have_field("payroll_account_additional_information")
          expect(page).to have_button(I18n.t("activities.income.payment_details.show.continue"))
          form = page.find("form.usa-form")
          expect(form[:action]).to include("next_employment_id=#{second_emp_id}")
          expect(page).not_to have_selector("input[type=hidden][name=next_employment_id]", visible: false)
        end

        it "shows the second job index when on the second employment" do
          get :show, params: { user: { account_id: account_id }, current_employment_id: second_emp_id }

          expect(response.body).to include("Job 2 of 2")
        end

        it "does not show the job count when only one employment is selected" do
          ActivityFlowEmploymentSummary.delete_all
          ActivityFlowEmploymentSummary.create!(activity_flow: flow, payroll_account: payroll_account, employment_id: first_emp_id, selected: true)

          get :show, params: { user: { account_id: account_id } }

          expect(response.body).not_to include("Job 1 of 1")
        end

        it "shows the only employment fully when only one is selected" do
          # Already have summaries from before block, but let's override with just one
          ActivityFlowEmploymentSummary.delete_all
          ActivityFlowEmploymentSummary.create!(activity_flow: flow, payroll_account: payroll_account, employment_id: first_emp_id, selected: true)

          get :show, params: { user: { account_id: account_id }, current_employment_id: first_emp_id }

          expect(response).to be_successful
          expect(assigns(:payroll_account_reports).length).to eq(1)
          expect(assigns(:next_employment_id)).to be_nil
          expect(response.body).to have_field("payroll_account_additional_information")
        end
      end

      it "describes a multi-month reporting window with month labels" do
        get :show, params: { user: { account_id: account_id } }

        start_month = I18n.l(flow.reporting_window_range.begin, format: :month_year)
        end_month = I18n.l(flow.reporting_window_range.end, format: :month_year)

        expect(response.body).to include("We have gathered your records from #{start_month} to #{end_month}.")
      end

      it "describes a single-month reporting window with one month label" do
        flow.update!(reporting_window_months: 1)

        get :show, params: { user: { account_id: account_id } }

        month = I18n.l(flow.reporting_window_range.begin, format: :month_year)
        expect(response.body).to include("We have gathered your records for #{month}.")
      end

      it "tracks viewed payment details with activity_flow_id" do
        expect(controller).to receive(:track_event).with(TrackEvent::ApplicantViewedPaymentDetails, anything).and_call_original
        allow(EventTrackingJob).to receive(:perform_later).with(TrackEvent::CbvPageView, anything, anything)
        expect(EventTrackingJob).to receive(:perform_later).with(TrackEvent::ApplicantViewedPaymentDetails, anything, hash_including(
          activity_flow_id: flow.id,
          invitation_id: flow.activity_flow_invitation_id,
          aggregator_account_id: payroll_account.id,
          employment_count: 1,
          has_employment_data: true,
          has_paystubs_data: true,
          has_income_data: true
        ))

        get :show, params: { user: { account_id: account_id } }
      end
    end

    context "for Argyle Bob (a Gig worker)" do
      let(:account_id) { ArgyleApiHelper::BOB_ACCOUNT_ID }

      before do
        create(
          :payroll_account,
          :argyle_fully_synced,
          flow: flow,
          aggregator_account_id: account_id
        )

        argyle_stub_request_identities_response("bob")
        argyle_stub_request_paystubs_response("bob")
        argyle_stub_request_gigs_response("bob")
        argyle_stub_request_account_response("bob")
        get :show, params: { user: { account_id: account_id } }
      end

      it "renders successfully" do
        expect(response).to be_successful
        expect(response.body).to include(I18n.t("components.report.monthly_summary_table.activity.gross_income"))
        expect(response.body).to include(I18n.t("components.report.monthly_summary_table.activity.mileage_expenses"))
        expect(response.body).to include(I18n.t("components.report.monthly_summary_table.activity.community_engagement_hours"))
      end

      context "with a tokenized employment-focused flow" do
        let(:invitation) { create(:activity_flow_invitation, employment_focused: true) }
        let(:flow) { create(:activity_flow, activity_flow_invitation: invitation, employment_focused: true) }

        it "shows the gig definitions in the monthly details answer" do
          answer = Capybara.string(response.body).find("#employment-payment-details-monthly-details-content")
          definitions = "#{questions_key}.monthly_details.gig"

          expect(answer).to have_selector("li", text: I18n.t("#{definitions}.accrued_gross_earnings"))
          expect(answer).to have_selector("li", text: I18n.t("#{definitions}.mileage_expenses"))
          expect(answer).to have_selector("em", text: I18n.t("#{definitions}.mileage_rate_note"))
          expect(answer).to have_selector("li", text: I18n.t("#{definitions}.total_hours_worked"))
        end
      end
    end

    context "with W-2 and gig jobs selected in a tokenized employment-focused flow" do
      let(:invitation) { create(:activity_flow_invitation, employment_focused: true) }
      let(:flow) { create(:activity_flow, activity_flow_invitation: invitation, employment_focused: true) }
      let(:payroll_account) { create(:payroll_account, :argyle_bob, flow: flow, with_employment_id: "emp_1") }

      before do
        create(:activity_flow_employment_summary, activity_flow: flow, payroll_account: payroll_account, employment_id: "emp_2", selected: true)
        ActivityFlowEmploymentSummary.where(activity_flow: flow, payroll_account: payroll_account).update_all(selected: true)

        identities = argyle_user_property_for("multi_employment", "identity")
        identities.fetch("results").first["employment_type"] = "full-time"
        stub_request(:get, %r{#{Aggregators::Sdk::ArgyleService::IDENTITIES_ENDPOINT}})
          .to_return(status: 200, body: identities.to_json, headers: { "Content-Type" => "application/json" })
        argyle_stub_request_paystubs_response("bob")
        argyle_stub_request_gigs_response("bob")
        argyle_stub_request_account_response("bob")

        get :show, params: {
          user: { account_id: payroll_account.aggregator_account_id },
          current_employment_id: "emp_1"
        }
      end

      it "shows definitions for both job types in the monthly details answer" do
        answer = Capybara.string(response.body).find("#employment-payment-details-monthly-details-content")

        expect(answer).to have_selector("li", text: I18n.t("#{questions_key}.monthly_details.gross_income"))
        expect(answer).to have_selector("li", text: I18n.t("#{questions_key}.monthly_details.gig.mileage_expenses"))
      end
    end

    context "for an Argyle W2 user like Kim but who has no data" do
      let(:account_id) { ArgyleApiHelper::KIM_ACCOUNT_ID }

      before do
        create(
          :payroll_account,
          :argyle_fully_synced,
          flow: flow,
          aggregator_account_id: account_id
        )

        argyle_stub_request_identities_response("kim")
        argyle_stub_request_paystubs_response("empty")
        argyle_stub_request_gigs_response("empty")
        argyle_stub_request_account_response("kim")
        get :show, params: { user: { account_id: account_id } }
      end

      it "renders successfully" do
        expect(response).to be_successful
        expect(response.body).to have_text(I18n.t("activities.income.payment_details.show.none_found"))
      end

      it "describes the missing income range with month labels" do
        start_month = I18n.l(flow.reporting_window_range.begin, format: :month_year)
        end_month = I18n.l(flow.reporting_window_range.end, format: :month_year)

        expect(response.body).to include("between #{start_month} and #{end_month}")
      end
    end
  end

  describe "#update" do
    let(:account_id) { "03e29160-f7e7-4a28-b2d8-813640e030d3" }
    let(:comment) { "This is a test comment" }
    let(:old_comment) { "Old comment" }
    let(:flow) { create(:activity_flow) }
    let!(:payroll_account) do
      create(
        :payroll_account,
        :pinwheel_fully_synced,
        flow: flow,
        aggregator_account_id: account_id,
        additional_information: old_comment,
      )
    end

    before do
      session[:flow_id] = flow.id
      session[:flow_type] = :activity
    end

    it "updates the account comment and redirects to next employment if provided, but does not publish yet" do
      payroll_account.update!(draft: true)
      next_emp_id = "next-emp-id"
      expect do
        patch :update, params: {
          user: { account_id: account_id },
          payroll_account: { additional_information: comment },
          next_employment_id: next_emp_id
        }
      end.to change { payroll_account.reload.additional_information }.to(comment)

      expect(response).to redirect_to(activities_flow_income_payment_details_path(user: { account_id: account_id }, current_employment_id: next_emp_id))
      expect(payroll_account.reload.draft).to be(true)
    end

    it "updates the account comment and creates a payroll account note" do
      expect do
        patch :update, params: {
          user: { account_id: account_id },
          payroll_account: { additional_information: comment },
          current_employment_id: "emp_123"
        }
      end.to change { payroll_account.reload.additional_information }.to(comment)
        .and change { payroll_account.payroll_account_notes.count }.by(1)

      note = payroll_account.payroll_account_notes.last
      expect(note.notes).to eq(comment)
      expect(note.employment_id).to eq("emp_123")
    end

    it "updates an existing payroll account note" do
      payroll_account.payroll_account_notes.create!(notes: "Old note", employment_id: "emp_123")

      expect do
        patch :update, params: {
          user: { account_id: account_id },
          payroll_account: { additional_information: comment },
          current_employment_id: "emp_123"
        }
      end.to change { payroll_account.payroll_account_notes.find_by(employment_id: "emp_123").notes }.from("Old note").to(comment)
    end

    it "updates the account comment" do
      expect do
        patch :update, params: {
          user: { account_id: account_id },
          payroll_account: { additional_information: comment }
        }
      end.to change { payroll_account.reload.additional_information }
        .from(old_comment)
        .to(comment)
    end

    it "publishes the new payroll account and queues the added alert" do
      payroll_account.update!(draft: true)

      patch :update, params: {
        user: { account_id: account_id },
        payroll_account: { additional_information: comment }
      }

      expect(payroll_account.reload.draft).to be(false)
      expect(flash[:activity_added]).to eq(:employment)
    end

    it "does not queue the added alert when saving an existing payroll account" do
      patch :update, params: {
        user: { account_id: account_id },
        payroll_account: { additional_information: comment }
      }

      expect(flash[:activity_added]).to be_nil
    end

    it "tracks saved payment details with activity_flow_id" do
      expect(controller).to receive(:track_event).with(TrackEvent::ApplicantSavedPaymentDetails, anything).and_call_original
      allow(EventTrackingJob).to receive(:perform_later).with("CbvPageView", anything, anything)
      expect(EventTrackingJob).to receive(:perform_later).with("ApplicantSavedPaymentDetails", anything, hash_including(
        activity_flow_id: flow.id,
        invitation_id: flow.activity_flow_invitation_id,
        additional_information_length: comment.length
      ))

      patch :update, params: {
        user: { account_id: account_id },
        payroll_account: { additional_information: comment }
      }
    end

    it "does not track saving an inaccessible payroll account" do
      expect(EventTrackingJob).not_to receive(:perform_later).with(TrackEvent::ApplicantSavedPaymentDetails, anything, anything)

      patch :update, params: { user: { account_id: "another-account" }, payroll_account: { additional_information: comment } }
    end
  end
end
