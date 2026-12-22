require "rails_helper"

RSpec.describe "Launcher", :js, type: :feature do
  include E2e::TestHelpers
  include_context "activity_hub"

  before do
    visit launcher_path
    verify_page(page, title: I18n.t("launcher.title"))
  end

  it "offers only supported invitations and clears stale links when inputs change" do
    select "LA LDH", from: "Agency"
    expect(page).to have_select("Invitation type", options: [ "Generic (Income)", "Tokenized (Income)", "Tokenized (Emmy CE Employment-focused)", "Tokenized (Emmy CE Unpaid-only)" ])
    expect(page).to have_no_select("Test persona")
    click_button "Generate link"
    expect(page).to have_field("Generated link", with: %r{/cbv/links/la_ldh})

    select "Tokenized (Emmy CE Employment-focused)", from: "Invitation type"
    expect(page).to have_no_field("Generated link")
    expect(page).to have_select("Test persona")
    fill_in "Session timeout (minutes)", with: "5"
    click_button "Generate link"
    expect(page).to have_field("Generated link", with: %r{/activities/start/})
    expect(ActivityFlowInvitation.last.development_overrides).to include("session_timeout_minutes" => "5")

    select "NH DHHS", from: "Agency"
    expect(page).to have_select("Invitation type", options: [ "Tokenized (Income)" ])
    expect(page).to have_no_field("Generated link")
    expect(page).to have_no_field("Reporting window (months)")
    expect(page).to have_field("Session timeout (minutes)")
  end

  it "opens LA unpaid-only invitations with the persona and reporting overrides" do
    select "LA LDH", from: "Agency"
    select "Tokenized (Emmy CE Unpaid-only)", from: "Invitation type"
    select "Jordan Testuser — Enrollment without an enrollment level", from: "Test persona"
    select "Renewal", from: "Reporting context"
    fill_in "Required renewal months", with: "4"
    click_button "Generate link"
    launched_window = window_opened_by { click_link "Open in new tab" }

    within_window launched_window do
      verify_page(page, title: I18n.t("activities.entries.show.title", benefit: "Medicaid"))
      flow = ActivityFlow.last
      expect(flow).to have_attributes(unpaid_work_only: true, reporting_window_type: "renewal", reporting_window_months: 6, renewal_required_months: 4)
      expect(flow.cbv_applicant).to have_attributes(first_name: "Jordan", last_name: "Testuser", individual_id: "123456789", date_of_birth: Date.new(1995, 6, 12))
    end
  end

  it "shows API validation errors without displaying a link" do
    select "Tokenized (Emmy CE)", from: "Invitation type"
    select "Renewal", from: "Reporting context"
    fill_in "Reporting window (months)", with: "2"
    fill_in "Required renewal months", with: "3"
    click_button "Generate link"
    expect(page).to have_selector("[role='alert']", text: "less than or equal to 2")
    expect(page).to have_no_field("Generated link")
  end
end
