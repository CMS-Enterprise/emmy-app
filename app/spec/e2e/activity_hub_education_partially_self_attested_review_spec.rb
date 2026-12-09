require "rails_helper"

RSpec.describe "Editing supplemental enrollment details", :js, type: :feature do
  include E2e::TestHelpers
  include_context "activity_hub"

  let(:invitation) { create(:activity_flow_invitation) }
  let(:flow) { invitation.activity_flows.sole }
  let(:education) do
    create(:education_activity, activity_flow: flow, data_source: :partially_self_attested, status: :succeeded,
      credit_hours: 4, additional_comments: nil)
  end
  let(:school) { "Riverside Community College" }
  let(:review_title) { I18n.t("activities.education.review.title_no_school_name") }

  around do |example|
    original_size = page.current_window.size
    page.current_window.resize_to(768, 1024)
    Timecop.freeze(Time.zone.local(2026, 10, 1)) { example.run }
  ensure
    page.current_window.resize_to(*original_size)
  end

  before do
    visit activities_flow_start_path(token: invitation.auth_token)
    verify_page(page, title: I18n.t("activities.entries.show.title", benefit: "Medicaid"))
    first_day = flow.reporting_window_range.begin
    create(:nsc_enrollment_term, :enrolled, education_activity: education, school_name: school,
      school_certified_on: first_day, supplemental_enrollment_status: "half_time")
    create(:nsc_enrollment_term, :less_than_half_time, education_activity: education, school_name: school,
      school_certified_on: first_day + 1.day, credit_hours: 2)
    visit review_activities_flow_education_path(id: education)
    verify_page(page, title: review_title)
  end

  it "lets the applicant edit an older certification from the tablet review table" do
    details = page.find("table", text: I18n.t("activities.education.review.enrollment_status_self_attested"))
    edit_link = details.find("tr", text: "Enrolled").find_link("Edit")
    expect(details.evaluate_script("this.getBoundingClientRect().right <= window.innerWidth")).to be(true)
    expect(edit_link.evaluate_script("this.getBoundingClientRect().right <= window.innerWidth")).to be(true)
    take_percy_snapshot("Education - verified and self-attested review")

    edit_link.click
    verify_page(page, title: I18n.t("activities.education.term_credit_hours.heading", school_name: school))

    select "I’m not sure", from: "Enrollment status"
    fill_in "Credit hours", with: "2.5"
    take_percy_snapshot("Education - supplemental credit hours")

    click_button I18n.t("activities.hub.save")
    verify_page(page, title: review_title)
    expect(page.find("tbody tr", text: "Enrolled")).to have_text("32.5")
  end
end
