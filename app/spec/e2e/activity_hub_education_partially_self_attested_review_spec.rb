require "rails_helper"

RSpec.describe "e2e Education mixed enrollment review flow", :js, type: :feature do
  include E2e::TestHelpers
  include_context "activity_hub"

  around do |ex|
    override_supported_providers([ :argyle ]) do
      e2e = E2e::MockingService.new(server_url: URI(page.server_url))
      e2e.use_recording("e2e_activity_flow", &ex)
    end
  end

  it "renders mixed enrollment details and routes to review and submit when half-time coverage is present" do # rubocop:disable RSpec/ExampleLength,RSpec/MultipleExpectations
    # Start at the activity hub
    invitation = create(:activity_flow_invitation)
    visit activities_flow_start_path(token: invitation.auth_token)
    verify_page(page, title: I18n.t("activities.entries.show.title", benefit: "Medicaid"))
    click_link I18n.t("activities.entries.show.continue")
    verify_page(page, title: I18n.t("activities.hub.title"))

    # Seed a partially self-attested education activity with mixed enrollments
    flow = ActivityFlow.last
    education_activity = create(
      :education_activity,
      activity_flow: flow,
      data_source: :partially_self_attested,
      status: :succeeded
    )

    create(
      :nsc_enrollment_term,
      :enrolled,
      education_activity: education_activity,
      school_name: "Riverside Community College",
      supplemental_enrollment_status: "less_than_half_time",
      school_certified_on: Date.new(2026, 9, 15),
      credit_hours: 4
    )
    create(
      :nsc_enrollment_term,
      education_activity: education_activity,
      school_name: "Pine Valley College",
      enrollment_status: :half_time
    )

    # --- Step 1: Review partially self-attested activity ---
    visit review_activities_flow_education_path(id: education_activity)
    verify_page(
      page,
      title: I18n.t("activities.education.review.title_no_school_name")
    )

    original_size = page.current_window.size
    begin
      page.current_window.resize_to(768, 1024)
      details = page.find("table", text: I18n.t("activities.education.review.enrollment_status_self_attested"))
      expect(details.evaluate_script("this.getBoundingClientRect().right <= window.innerWidth")).to be(true)
      edit_link = details.find(".desktop-edit-link a")
      expect(edit_link.evaluate_script("this.getBoundingClientRect().right <= window.innerWidth")).to be(true)
    ensure
      page.current_window.resize_to(*original_size)
    end
    click_button I18n.t("activities.education.review.save")
    verify_page(page, title: I18n.t("activities.summary.title"))
  end

  it "saves back to the activity hub when no half-time coverage is present" do # rubocop:disable RSpec/MultipleExpectations
    visit URI(root_url).request_uri
    visit activities_flow_entry_path(client_agency_id: "sandbox")
    click_link I18n.t("activities.entries.show.continue")
    verify_page(page, title: I18n.t("activities.hub.title"))

    flow = ActivityFlow.last
    education_activity = create(
      :education_activity,
      activity_flow: flow,
      data_source: :partially_self_attested,
      status: :succeeded
    )

    first_month = flow.reporting_months.first
    second_month = flow.reporting_months.second

    create(
      :nsc_enrollment_term,
      :less_than_half_time,
      education_activity: education_activity,
      school_name: "Riverside Community College",
      credit_hours: 4,
      term_begin: first_month,
      term_end: second_month.end_of_month
    )

    visit review_activities_flow_education_path(id: education_activity)
    verify_page(
      page,
      title: I18n.t("activities.education.review.title_no_school_name")
    )

    click_button I18n.t("activities.education.review.save")
    verify_page(page, title: I18n.t("activities.hub.title"))
    expect(page).to have_button(I18n.t("activities.hub.review_and_submit"))
  end
end
