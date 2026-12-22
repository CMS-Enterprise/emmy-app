require "rails_helper"

RSpec.describe "Launcher", :js, type: :feature do
  include E2e::TestHelpers
  include_context "activity_hub"

  before do
    visit launcher_path
    verify_page(page, title: I18n.t("launcher.title"))
  end

  it "offers only supported invitation cards and clears stale links when inputs change" do
    select "LA LDH", from: "Agency"
    expect(page).to have_checked_field("Generic (Income)", visible: :all)
    expect(page).to have_selector("label", text: "Tokenized (Emmy CE Employment-focused)", exact_text: true)
    expect(page).to have_selector("label", text: "Tokenized (Emmy CE Unpaid-only)", exact_text: true)
    expect(page).to have_no_selector("label", text: "Tokenized (Emmy CE)", exact_text: true)
    expect(page).to have_no_button("NSC Test Scenarios")
    expect(page).to have_no_button("View as cURL command")
    click_button "Generate link"
    expect(page).to have_field("Generated link", with: %r{/cbv/links/la_ldh})

    choose "Tokenized (Emmy CE Employment-focused)", allow_label_click: true
    expect(page).to have_no_field("Generated link")
    expect(page).to have_selector("button[aria-expanded='false']", text: "NSC Test Scenarios")
    expect(page).to have_selector("button[aria-expanded='false']", text: "Session Settings")
    click_button "Session Settings"
    fill_in "Session timeout (minutes)", with: "5"
    click_button "Generate link"
    expect(page).to have_field("Generated link", with: %r{/activities/start/})
    expect(ActivityFlowInvitation.last.development_overrides).to include("session_timeout_minutes" => "5")

    select "NH DHHS", from: "Agency"
    expect(page).to have_checked_field("Tokenized (Income)", visible: :all)
    expect(page).to have_selector("[data-launcher-target='invitationOption']", count: 1)
    expect(page).to have_no_field("Generated link")
    expect(page).to have_no_button("Reporting Window")
    expect(page).to have_field("Session timeout (minutes)")
  end

  it "opens LA unpaid-only invitations with the persona and API reporting window" do
    select "LA LDH", from: "Agency"
    choose "Tokenized (Emmy CE Unpaid-only)", allow_label_click: true
    click_button "Emmy Education Test Scenarios"
    choose "Jordan Testuser — Enrollment without an enrollment level", allow_label_click: true
    click_button "Emmy Education Test Scenarios"
    click_button "Reporting Window"
    expect(page).to have_checked_field("Last complete month", visible: :all)
    choose "Last 12 complete months", allow_label_click: true
    click_button "Generate link"
    launched_window = window_opened_by { click_link "Open in new tab" }

    within_window launched_window do
      verify_page(page, title: I18n.t("activities.entries.show.title", benefit: "Medicaid"))
      flow = ActivityFlow.last
      expect(flow).to have_attributes(unpaid_work_only: true, reporting_window_months: 12)
      expect(flow.activity_flow_invitation.verification_range).to eq("last_12_complete_months")
      expect(flow.cbv_applicant).to have_attributes(first_name: "Jordan", last_name: "Testuser", individual_id: "123456789", date_of_birth: Date.new(1995, 6, 12))
    end
  end

  it "keeps one persona selected across the two accordions" do
    choose "Tokenized (Emmy CE)", allow_label_click: true
    expect(page).to have_checked_field("Sample Testuser — Sample data", visible: :all)
    click_button "NSC Test Scenarios"
    choose "Lynette Oyola — NSC full-time enrollment", allow_label_click: true
    click_button "Emmy Education Test Scenarios"
    choose "Jordan Testuser — Enrollment without an enrollment level", allow_label_click: true
    expect(page).to have_unchecked_field("Lynette Oyola — NSC full-time enrollment", visible: :all)
    expect(page).to have_unchecked_field("Sample Testuser — Sample data", visible: :all)
    verify_page(page, title: I18n.t("launcher.title"))
  end

  it "shows API validation errors without displaying a link" do
    choose "Tokenized (Emmy CE)", allow_label_click: true
    click_button "Session Settings"
    find_field("Session timeout (minutes)").execute_script("this.removeAttribute('max')")
    fill_in "Session timeout (minutes)", with: "121"
    click_button "Generate link"
    expect(page).to have_selector("[role='alert']", text: "less than or equal to 120")
    expect(page).to have_no_field("Generated link")
  end

  it "previews and copies a tokenized request, then generates a link with the same settings" do
    select "LA LDH", from: "Agency"
    choose "Tokenized (Emmy CE Unpaid-only)", allow_label_click: true
    click_button "Session Settings"
    fill_in "Session timeout (minutes)", with: "5"
    click_button "Reporting Window"
    choose "Last 12 complete months", allow_label_click: true
    expect do
      click_button "View as cURL command"
      expect(page).to have_field("cURL command", with: %r{/api/v2/community-engagement/invitations})
    end.not_to change(ActivityFlowInvitation, :count)
    command = find_field("cURL command").value
    expect(command).to include('"Authorization: Bearer $EMMY_TOKEN"', '"unpaid_work_only": true', '"verification_range": "last_12_complete_months"', '"session_timeout_minutes": "5"')
    expect(page).to have_no_field("Generated link")
    page.execute_script("Object.defineProperty(navigator, 'clipboard', { configurable: true, value: { writeText: async (text) => { window.copiedCommand = text } } })")
    click_button "Copy cURL command"
    expect(page).to have_selector("[role='status']", text: "cURL command copied.")
    expect(page.evaluate_script("window.copiedCommand")).to eq(command)
    verify_page(page, title: I18n.t("launcher.title"))

    click_button "Generate link"
    expect(page).to have_field("Generated link", with: %r{/activities/start/})
    expect(page).to have_no_field("cURL command")
    expect(ActivityFlowInvitation.last).to have_attributes(unpaid_work_only: true, verification_range: "last_12_complete_months", development_overrides: { "session_timeout_minutes" => "5" })
  end

  it "clears a stale command when settings change and selects it if clipboard access fails" do
    choose "Tokenized (Income)", allow_label_click: true
    click_button "View as cURL command"
    expect(page).to have_field("cURL command", with: %r{/api/v1/invitations})
    page.execute_script("Object.defineProperty(navigator, 'clipboard', { configurable: true, value: { writeText: async () => { throw new Error('Denied') } } })")
    click_button "Copy cURL command"
    expect(page).to have_no_selector("[role='status']", text: "cURL command copied.")
    expect(find_field("cURL command").evaluate_script("this.value.substring(this.selectionStart, this.selectionEnd)")).to eq(find_field("cURL command").value)

    select "NH DHHS", from: "Agency"
    expect(page).to have_no_field("cURL command")
    click_button "View as cURL command"
    expect(page).to have_field("cURL command", with: /case_number/)
    select "LA LDH", from: "Agency"
    choose "Generic (Income)", allow_label_click: true
    expect(page).to have_no_field("cURL command")
    expect(page).to have_no_button("View as cURL command")
  end
end
