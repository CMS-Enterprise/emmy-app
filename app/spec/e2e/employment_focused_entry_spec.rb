require "rails_helper"

RSpec.describe "Employment-focused entry navigation", :js, type: :feature do
  include E2e::TestHelpers
  include_context "activity_hub"

  let(:applicant) { create(:cbv_applicant, first_name: "Lisa", last_name: "Williams") }
  let(:invitation) { create(:activity_flow_invitation, employment_focused: true, cbv_applicant: applicant) }
  let(:reporting_for_text) {
    I18n.t("activities.reporting_for.text_html", name: "#{applicant.first_name} #{applicant.last_name}")
  }

  context "with common questions" do
    let(:questions_key) { "activities.entries.employment_focused.common_questions" }
    let(:what_is_emmy) { I18n.t("#{questions_key}.what_is_emmy.title") }
    let(:do_i_need_to_use_emmy) { I18n.t("#{questions_key}.do_i_need_to_use_emmy.title") }
    let(:what_is_emmy_body) { I18n.t("#{questions_key}.what_is_emmy.body") }
    let(:do_i_need_to_use_emmy_body) do
      I18n.t("#{questions_key}.do_i_need_to_use_emmy.body", agency_name: I18n.t("shared.agency_full_name.sandbox"))
    end

    before do
      invitation.update!(development_overrides: { reporting_window_months: 1, reporting_window_start: "2026-09-01" })
      visit activities_flow_start_path(token: invitation.auth_token)
    end

    it "lets applicants open and close each answer independently" do
      verify_page(page, title: I18n.t("activities.entries.show.employment_focused.header"))

      expect(page).to have_selector("h2", text: I18n.t("activities.common_questions.heading"))
      expect(page).to have_no_text(what_is_emmy_body)
      expect(page).to have_no_text(do_i_need_to_use_emmy_body)

      click_button what_is_emmy
      expect(page).to have_text(what_is_emmy_body)
      click_button do_i_need_to_use_emmy
      expect(page).to have_text(do_i_need_to_use_emmy_body)
      expect(page).to have_text(what_is_emmy_body)
      take_percy_snapshot("Employment reporting - common questions expanded")

      click_button what_is_emmy
      expect(page).to have_no_text(what_is_emmy_body)
      expect(page).to have_text(do_i_need_to_use_emmy_body)
    end
  end

  it "routes employment-focused in-kind work through manual income and hours entry while preserving the in-kind compensation type" do
    invitation.update!(development_overrides: { reporting_window_months: 3 })
    visit activities_flow_start_path(token: invitation.auth_token)

    verify_page(page, title: I18n.t("activities.entries.show.employment_focused.header"))

    click_link I18n.t("activities.entries.show.employment_focused.get_started")

    verify_page(page, title: "Choose how you want to add your job")
    choose I18n.t("activities.employment.add_your_work.show.employment_focused.options.unpaid.label"), allow_label_click: true
    click_button I18n.t("continue")
    verify_page(page, title: I18n.t("activities.employment_info.title"))
    fill_in "employment_activity_employer_name", with: "Example Employer"
    click_button I18n.t("activities.employment_info.continue")

    verify_page(page, title: I18n.t("activities.employment.month_selections.edit.title", employer_name: "Example Employer"))
    activity = invitation.activity_flows.last.employment_activities.last
    month = activity.activity_flow.reporting_months.first
    check I18n.l(month, format: :month_year), allow_label_click: true
    click_button I18n.t("activities.employment.month_selections.edit.continue")

    verify_page(page, title: I18n.t("activities.employment.hours_input.heading", organization: "Example Employer"))
    fill_in "employment_activity_month_gross_income", with: "125"
    fill_in "employment_activity_month_hours", with: "10"
    click_button I18n.t("activities.employment.hours_input.continue")

    verify_page(page, title: I18n.t("activities.document_uploads.new.title", name: "Example Employer"))
    expect(activity.employment_activity_months.sole).to have_attributes(gross_income: 125, hours: 10)
    click_button I18n.t("activities.document_uploads.new.continue")
    click_button I18n.t("activities.document_uploads.new.empty_confirmation.continue")

    verify_page(page, title: I18n.t("activities.employment.review.title", employer_name: "Example Employer"))
    expect(page).to have_text("$125.00")
    click_button I18n.t("activities.employment.review.save")

    verify_page(page, title: I18n.t("activities.employment.add_your_work.add_jobs.header"))
    expect(activity.reload).to be_unpaid_or_in_kind
    visit edit_activities_flow_income_employment_path(id: activity)
    verify_page(page, title: I18n.t("activities.employment_info.edit_title"))
  end

  context "with a job already added" do
    let(:applicant) do
      create(:cbv_applicant, client_agency_id: "la_ldh", first_name: "Lisa", last_name: "Williams", date_of_birth: nil)
    end
    let(:invitation) do
      create(:activity_flow_invitation, client_agency_id: "la_ldh", employment_focused: true, cbv_applicant: applicant)
    end
    let(:flow) { invitation.activity_flows.sole }
    let(:first_job) { create(:employment_activity, activity_flow: flow, employer_name: "Acme Co", created_at: 1.minute.ago) }
    let(:add_jobs_title) { I18n.t("activities.employment.add_your_work.add_jobs.header") }
    let(:submit_label) { I18n.t("activities.employment.add_your_work.add_jobs.submit") }

    before do
      invitation.update!(development_overrides: { reporting_window_months: 1, reporting_window_start: "2025-12-01" })
      visit activities_flow_start_path(token: invitation.auth_token)
      verify_page(page, title: I18n.t("activities.entries.show.employment_focused.header"))
      create(:employment_activity_month, employment_activity: first_job, gross_income: 500, hours: 40)
      visit activities_flow_income_add_jobs_path
      verify_page(page, title: add_jobs_title)
    end

    it "adds a second job and lists both jobs newest first on review" do
      expect(page).to have_text(flow.reporting_window_display)
      expect(page).to have_text(first_job.employer_name)
      click_button submit_label
      expect(page).to have_selector(".usa-alert--error", text: I18n.t("shared.next_path.notice_no_answer"))
      verify_page(page, title: add_jobs_title)
      take_percy_snapshot("Employment reporting - missing add another job answer")

      find("label[for='additional_jobs_true']").click
      click_button submit_label
      verify_page(page, title: I18n.t("activities.employment.add_your_work.show.employment_focused.header"))
      find("label[for='add_work_method_enter_paid_manually']").click
      click_button I18n.t("continue")

      verify_page(page, title: I18n.t("activities.employment_info.title"))
      expect(page).to have_text(reporting_for_text, count: 1)
      fill_in I18n.t("activities.employment_info.employer_name"), with: "Beta Staffing"
      click_button I18n.t("activities.employment_info.continue")

      verify_page(page, title: I18n.t("activities.employment.hours_input.heading", organization: "Beta Staffing"))
      fill_in "employment_activity_month_gross_income", with: "300"
      fill_in "employment_activity_month_hours", with: "20"
      click_button I18n.t("activities.employment.hours_input.continue")

      verify_page(page, title: I18n.t("activities.document_uploads.new.title", name: "Beta Staffing"))
      click_button I18n.t("activities.document_uploads.new.continue")
      click_button I18n.t("activities.document_uploads.new.empty_confirmation.continue")

      verify_page(page, title: I18n.t("activities.employment.review.title", employer_name: "Beta Staffing"))
      click_button I18n.t("activities.employment.review.save")
      verify_page(page, title: add_jobs_title)
      expect(page).to have_text(reporting_for_text, count: 1)
      expect(page).to have_text(first_job.employer_name)
      expect(page).to have_text("Beta Staffing")

      find("label[for='additional_jobs_false']").click
      click_button submit_label
      verify_page(page, title: I18n.t("activities.activities.employment_focused_review.header"))
      expect(page).to have_selector("h2", text: "Job 1: Beta Staffing")
      expect(page).to have_selector("h2", text: "Job 2: Acme Co")
      expect(flow.reload.identity).to be_nil
      expect(applicant.reload.date_of_birth).to be_nil
    end
  end
end
