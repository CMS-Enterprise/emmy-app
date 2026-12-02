require "rails_helper"

RSpec.describe "Student enrollment history", :js, type: :feature do
  include E2e::TestHelpers
  include_context "activity_hub"

  let(:invitation) { create(:activity_flow_invitation) }
  let(:flow) { invitation.activity_flows.order(:created_at).last }
  let(:education) { create(:education_activity, activity_flow: flow, status: :succeeded) }

  before do
    visit activities_flow_start_path(token: invitation.auth_token)
    verify_page(page, title: I18n.t("activities.entries.show.title", benefit: "Medicaid"))
    profile = Launcher::FakeNscScenarios.by_key("duplicate_enrollments_dedupe")
    identity = create(:identity, first_name: profile.first_name, last_name: profile.last_name, date_of_birth: profile.date_of_birth)
    flow.update!(identity: identity, created_at: Time.zone.local(2026, 10, 1), reporting_window_months: 3)
    Launcher::FakeNscDataFetcherService.new(education_activity: education).fetch
  end

  it "expands same-term enrolled history by default and lets the user collapse it on mobile" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 1, mobile: true)
    visit edit_activities_flow_education_path(id: education)
    verify_page(page, title: I18n.t("activities.education.edit.header"))

    expect(page).to have_text("Leave of absence (as of August 3, 2026)", normalize_ws: true)
    expect(page).to have_selector("h2", text: "Enrollment #2 information")
    expect(page).to have_selector("button[aria-expanded='true']", text: "Enrollment status history (2)")
    expect(page).to have_text("Withdrawn (as of August 2, 2026)", normalize_ws: true)
    expect(page).to have_text("#{I18n.t('components.enrollment_term_table_component.status.enrolled')} (as of August 1, 2026)", normalize_ws: true)
    expect(page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")).to be(true)
    click_button "Enrollment status history"
    expect(page).to have_no_text("Withdrawn (as of August 2, 2026)", normalize_ws: true)
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  it "matches initial enrollment groups and shows history as term rows on review" do
    visit edit_activities_flow_education_path(id: education)
    verify_page(page, title: I18n.t("activities.education.edit.header"))
    initial_headings = page.all("h2").map(&:text)
    initial_dates = page.all("td[data-label='#{I18n.t('components.enrollment_term_table_component.enrollment_term')}']").map(&:text)

    visit review_activities_flow_education_path(id: education)
    verify_page(page, title: I18n.t("activities.education.review.title_no_school_name"))

    expect(page).to have_selector("h3", text: I18n.t("activities.summary.education.enrollment_details"), count: 1)
    expect(page).to have_selector("h3", text: I18n.t("activities.summary.education.term_details"), count: 1)
    expect(page.all("h2").map(&:text)).to eq(initial_headings)
    expect(page).to have_no_button("Enrollment status history")
    term_tables = page.all("table", text: I18n.t("activities.summary.education.term_details"), count: 1)
    expect(term_tables).to all(have_selector("thead", visible: true))
    expect(page).to have_selector("h3", text: I18n.t("activities.education.review.additional_details"), count: 1)
    expect(page.find("td[data-label='#{I18n.t('components.enrollment_term_table_component.enrollment_term')}']").text).to eq(initial_dates.last)
    expect(term_tables.first.all("tbody tr").first.find("[data-label='#{I18n.t('activities.education.review.term')}']").text).to eq(initial_dates.first)
    history_rows = page.find("table", text: "Leave of absence").all("tbody tr", count: 3)
    expect(history_rows.map { |row| row.find("td[data-label='#{I18n.t('components.enrollment_term_table_component.most_recent_enrollment_status')}']").text.squish }).to eq([
      "Leave of absence (as of August 3, 2026)",
      "Withdrawn (as of August 2, 2026)",
      "Enrollment status not released by school (as of August 1, 2026)"
    ])
    expect(term_tables).to all(have_selector("td[data-label='#{I18n.t('components.enrollment_term_table_component.most_recent_enrollment_status')}']"))
    expect(term_tables).to all(have_no_text("Harborview College"))
    expect(page).to have_text("Leave of absence")
    expect(page).to have_text("Withdrawn")
    expect(page).to have_text(I18n.t("activities.education.review.enrolled"))

    visit activities_flow_summary_path
    verify_page(page, title: I18n.t("activities.summary.title"))
    summary_table = page.find("table", text: "Leave of absence")
    expect(summary_table).to have_selector("td[data-label='#{I18n.t('activities.education.review.term')}']", count: 1)
    expect(summary_table).to have_selector("td[data-label='#{I18n.t('components.enrollment_term_table_component.enrollment_status')}']", count: 3)
    expect(page).to have_no_button("Enrollment status history")
  end

  it "uses horizontal rules without boxes or column headings in the enrollment and history tables" do
    visit edit_activities_flow_education_path(id: education)
    verify_page(page, title: I18n.t("activities.education.edit.header"))
    # The history accordion for Enrollment #2 is expanded by default in this scenario.
    expect(page).to have_selector("button[aria-expanded='true']", text: "Enrollment status history (2)")

    expect(page).to have_no_selector("table.details-table thead", visible: true)
    page.all("table.details-table", count: 3).each do |table|
      borders = page.evaluate_script(<<~JS, table)
        [getComputedStyle(arguments[0]).borderLeftWidth,
         getComputedStyle(arguments[0].querySelector("tbody td")).borderLeftWidth,
         getComputedStyle(arguments[0].querySelector("tbody tr")).borderTopWidth]
      JS
      expect(borders).to eq([ "0px", "0px", "2px" ])
    end
  end
end
