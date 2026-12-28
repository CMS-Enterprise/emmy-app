require "rails_helper"

RSpec.describe "Launcher", :js, type: :feature do
  include E2e::TestHelpers
  include_context "activity_hub"

  before do
    visit launcher_path
    verify_page(page, title: I18n.t("launcher.title"))
  end

  it "groups all invitation cards by product for every agency" do
    select "Louisiana Department of Health (la_ldh)", from: "Agency"
    expect(page).to have_checked_field("Generic", visible: :all)
    within("#invitation-income") do
      expect(page).to have_selector("h3", text: "Emmy Income")
      expect(page).to have_selector("label", count: 2)
    end
    within("#invitation-ce") do
      expect(page).to have_selector("h3", text: "Emmy CE", exact_text: true)
      expect(page).to have_selector("label", count: 3)
      expect(page).to have_field("Emmy Community Engagement", disabled: false, visible: :all)
      expect(page).to have_selector("label", text: "Emmy Employment Tokenized Link for Emmy CE Employment-focused flow.", normalize_ws: true, exact_text: true)
      expect(page).to have_selector("label", text: "Emmy Community Engagement Tokenized Link for Emmy CE flow.", normalize_ws: true, exact_text: true)
    end

    select "NH DHHS Bureau of Family Assistance (nh_dhhs)", from: "Agency"
    expect(page).to have_selector("[data-launcher-target='invitationOption']", count: 5)

    select "Test Agency (sandbox)", from: "Agency"
    expect(page).to have_selector("[data-launcher-target='invitationOption']", count: 5)
  end

  it "shows a notice only when the selected invitation type is unused by the agency" do
    expect(page).to have_no_selector("[role='status']")
    select "Louisiana Department of Health (la_ldh)", from: "Agency"
    expect(page).to have_no_selector("[role='status']")
    choose "Emmy Community Engagement", allow_label_click: true
    expect(page).to have_selector("[role='status']", text: "This invitation type is not currently in use by the Louisiana Department of Health (la_ldh) agency.", exact_text: true)
    verify_page(page, title: I18n.t("launcher.title"))

    select "NH DHHS Bureau of Family Assistance (nh_dhhs)", from: "Agency"
    expect(page).to have_no_selector("[role='status']")
    choose "Emmy Community Engagement", allow_label_click: true
    expect(page).to have_selector("[role='status']", text: "This invitation type is not currently in use by the NH DHHS Bureau of Family Assistance (nh_dhhs) agency.", exact_text: true)
    choose "Tokenized", allow_label_click: true
    expect(page).to have_no_selector("[role='status']")
    choose "Generic", allow_label_click: true
    expect(page).to have_selector("[role='status']", text: "This invitation type is not currently in use by the NH DHHS Bureau of Family Assistance (nh_dhhs) agency.", exact_text: true)

    select "Louisiana Department of Health (la_ldh)", from: "Agency"
    expect(page).to have_no_selector("[role='status']")
  end

  it "selects the first invitation in use when changing agencies and clears stale links" do
    select "Louisiana Department of Health (la_ldh)", from: "Agency"
    expect(page).to have_no_button("NSC Test Scenarios")
    expect(page).to have_no_button("View as cURL command")
    click_button "Generate link"
    expect(page).to have_field("Generated link", with: %r{/cbv/links/la_ldh})
    expect(page).to have_selector("h2", text: "Generated link")

    choose "Emmy Employment", allow_label_click: true
    expect(page).to have_no_field("Generated link")
    expect(page).to have_selector("button[aria-expanded='false']", text: "NSC Test Scenarios")
    expect(page).to have_selector("button[aria-expanded='false']", text: "Session Settings")
    click_button "Session Settings"
    fill_in "Session timeout (minutes)", with: "5"
    click_button "Generate link"
    expect(page).to have_field("Generated link", with: %r{/activities/start/})
    expect(ActivityFlowInvitation.last.development_overrides).to include("session_timeout_minutes" => "5")

    select "NH DHHS Bureau of Family Assistance (nh_dhhs)", from: "Agency"
    expect(page).to have_checked_field("Tokenized", visible: :all)
    expect(page).to have_selector("label", text: "Emmy Employment Tokenized Link for Emmy CE Employment-focused flow.", normalize_ws: true, exact_text: true)
    expect(page).to have_no_field("Generated link")
    expect(page).to have_no_button("Reporting Window")
    expect(page).to have_field("Session timeout (minutes)")
    choose "Emmy Employment", allow_label_click: true
    click_button "Generate link"
    expect(page).to have_field("Generated link", with: %r{/activities/start/})
    expect(ActivityFlowInvitation.last.cbv_applicant).to have_attributes(client_agency_id: "nh_dhhs", first_name: "Sample", last_name: "Testuser", individual_id: "123456789")
    choose "Tokenized", allow_label_click: true
    expect(page).to have_no_button("Reporting Window")
    expect(page).to have_field("Session timeout (minutes)")

    select "Test Agency (sandbox)", from: "Agency"
    expect(page).to have_checked_field("Generic", visible: :all)
    expect(page).to have_no_button("View as cURL command")
  end

  it "opens a generic NH link for testing even though the agency does not use it" do
    select "NH DHHS Bureau of Family Assistance (nh_dhhs)", from: "Agency"
    choose "Generic", allow_label_click: true
    click_button "Generate link"
    expect(page).to have_field("Generated link", with: %r{/cbv/links/nh_dhhs})
    launched_window = window_opened_by { click_link "Open in new tab" }

    within_window launched_window do
      verify_page(page, title: I18n.t("cbv.entries.show.header"))
      expect(CbvFlow.last.cbv_applicant.client_agency_id).to eq("nh_dhhs")
    end
  end

  it "opens LA unpaid-only invitations with the persona and API reporting window" do
    select "Louisiana Department of Health (la_ldh)", from: "Agency"
    choose "Emmy Unpaid Work", allow_label_click: true
    click_button "Emmy Education Test Scenarios"
    choose "Jordan Testuser", allow_label_click: true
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

  it "applies custom reporting values only while Custom is selected" do
    choose "Emmy Community Engagement", allow_label_click: true
    click_button "Reporting Window"
    expect(page).to have_no_field("Reporting window (months)")
    choose "Custom", allow_label_click: true
    expect(page).to have_field("Reporting window (months)", with: "1")
    expect(page).to have_field("Required months", with: "1")
    expect(page).to have_field("Reporting window start date", with: Date.current.iso8601)
    fill_in "Reporting window (months)", with: "6"
    fill_in "Required months", with: "4"
    fill_in "Reporting window start date", with: Date.new(2026, 5, 15)
    click_button "View as cURL command"
    expect(page).to have_field("cURL command", with: /"reporting_window_months": "6"/)
    expect(find_field("cURL command").value).to include('"renewal_required_months": "4"', '"reporting_window_start": "2026-05-15"')
    verify_page(page, title: I18n.t("launcher.title"))
    click_button "Generate link"
    launched_window = window_opened_by { click_link "Open in new tab" }

    within_window launched_window do
      verify_page(page, title: I18n.t("activities.entries.show.title", benefit: "Medicaid"))
      expect(ActivityFlow.last).to have_attributes(reporting_window_months: 6, required_month_count: 4)
      expect(ActivityFlow.last.reporting_window_range).to eq(Date.new(2026, 5, 1)..Date.new(2026, 10, 31))
    end

    choose "Last 12 complete months", allow_label_click: true
    expect(page).to have_no_field("Generated link")
    expect(page).to have_field("Reporting window (months)", disabled: true, visible: :all)
    click_button "View as cURL command"
    expect(page).to have_field("cURL command", with: /"verification_range": "last_12_complete_months"/)
    expect(find_field("cURL command").value).not_to include("reporting_window_months", "renewal_required_months", "reporting_window_start")

    choose "Custom", allow_label_click: true
    expect(page).to have_no_field("cURL command")
    expect(page).to have_field("Reporting window (months)", with: "6")
    choose "Tokenized", allow_label_click: true
    expect(page).to have_no_button("Reporting Window")
    click_button "Generate link"
    expect(page).to have_field("Generated link", with: %r{/start/})
    expect(CbvFlowInvitation.last.development_overrides).to eq({})
  end

  it "opens an immediately expired CE link and restores normal expiration when unchecked" do
    choose "Emmy Community Engagement", allow_label_click: true
    click_button "Session Settings"
    expect(page).to have_unchecked_field("Expire invitation immediately", visible: :all)
    check "Expire invitation immediately", allow_label_click: true
    click_button "Generate link"
    launched_window = window_opened_by { click_link "Open in new tab" }

    within_window launched_window do
      verify_page(page, title: I18n.t("activities.expired_invitations.show.title"))
    end

    uncheck "Expire invitation immediately", allow_label_click: true
    expect(page).to have_no_field("Generated link")
    click_button "Generate link"
    expect(page).to have_field("Generated link", with: %r{/activities/start/})
    expect(ActivityFlowInvitation.last).not_to be_expired
  end

  it "opens an immediately expired income link" do
    choose "Tokenized", allow_label_click: true
    click_button "Session Settings"
    check "Expire invitation immediately", allow_label_click: true
    click_button "Generate link"
    launched_window = window_opened_by { click_link "Open in new tab" }

    within_window launched_window do
      verify_page(page, title: I18n.t("cbv.expired_invitations.show.title"))
      expect(page).to have_current_path(cbv_flow_expired_invitation_path(client_agency_id: "sandbox", locale: :en))
    end
  end

  it "keeps one persona selected across the two accordions" do
    choose "Emmy Community Engagement", allow_label_click: true
    expect(page).to have_checked_field("Sample Testuser", visible: :all)
    click_button "NSC Test Scenarios"
    choose "Lynette Oyola", allow_label_click: true
    click_button "Emmy Education Test Scenarios"
    choose "Jordan Testuser", allow_label_click: true
    expect(page).to have_unchecked_field("Lynette Oyola", visible: :all)
    expect(page).to have_unchecked_field("Sample Testuser", visible: :all)
    verify_page(page, title: I18n.t("launcher.title"))
  end

  it "prefills indexing fields and resets them when the persona or invitation changes" do
    select "Louisiana Department of Health (la_ldh)", from: "Agency"
    choose "Emmy Employment", allow_label_click: true
    click_button "Indexing Fields"
    expect(page).to have_field("First name", with: "Sample")
    expect(page).to have_field("Individual ID", with: "123456789")
    expect(page).to have_no_field("Date of birth")
    fill_in "First name", with: "Edited"

    click_button "NSC Test Scenarios"
    choose "Lynette Oyola", allow_label_click: true
    expect(page).to have_field("First name", with: "Lynette")
    expect(page).to have_field("Last name", with: "Oyola")
    choose "Tokenized", allow_label_click: true
    expect(page).to have_field("Document ID", with: "123456789")
    expect(page).to have_no_field("First name")
    fill_in "Document ID", with: "0007788"

    select "NH DHHS Bureau of Family Assistance (nh_dhhs)", from: "Agency"
    expect(page).to have_field("First name", with: "Lynette")
    expect(page).to have_field("Case number", with: "123456789")
    expect(page).to have_field("Date of birth", with: "1988-10-24")
    expect(page).to have_no_field("Document ID")
    select "Louisiana Department of Health (la_ldh)", from: "Agency"
    expect(page).to have_checked_field("Generic", visible: :all)
    expect(page).to have_no_button("Indexing Fields")
    choose "Tokenized", allow_label_click: true
    expect(page).to have_field("Document ID", with: "123456789")
    choose "Generic", allow_label_click: true
    expect(page).to have_no_button("Indexing Fields")
  end

  it "uses edited indexing fields for both cURL previews and generated invitations" do
    select "Louisiana Department of Health (la_ldh)", from: "Agency"
    choose "Emmy Unpaid Work", allow_label_click: true
    click_button "Indexing Fields"
    fill_in "First name", with: "Avery"
    fill_in "Last name", with: "Example"
    fill_in "Individual ID", with: "000001234"
    fill_in "Date of birth", with: Date.new(1992, 3, 4)
    click_button "View as cURL command"
    expect(page).to have_field("cURL command", with: /"first_name": "Avery"/)
    command = find_field("cURL command").value
    expect(command).to include('"last_name": "Example"', '"individual_id": "000001234"', '"date_of_birth": "1992-03-04"')
    verify_page(page, title: I18n.t("launcher.title"))

    click_button "Generate link"
    expect(page).to have_field("Generated link", with: %r{/activities/start/})
    expect(ActivityFlowInvitation.last.cbv_applicant).to have_attributes(first_name: "Avery", last_name: "Example", individual_id: "000001234", date_of_birth: Date.new(1992, 3, 4))
    fill_in "First name", with: "Changed"
    expect(page).to have_no_field("Generated link")
    click_button "View as cURL command"
    expect(page).to have_field("cURL command", with: /"first_name": "Changed"/)
  end

  it "sends intentionally cleared indexing values to API validation" do
    choose "Emmy Employment", allow_label_click: true
    click_button "Indexing Fields"
    fill_in "First name", with: ""
    click_button "Generate link"
    expect(page).to have_selector("[role='alert']", text: I18n.t("api.v2.fields.first_name.blank"))
    expect(page).to have_no_field("Generated link")
  end

  it "shows API validation errors without displaying a link" do
    choose "Emmy Community Engagement", allow_label_click: true
    click_button "Session Settings"
    find_field("Session timeout (minutes)").execute_script("this.removeAttribute('max')")
    fill_in "Session timeout (minutes)", with: "121"
    click_button "Generate link"
    expect(page).to have_selector("[role='alert']", text: "less than or equal to 120")
    expect(page).to have_no_field("Generated link")
  end

  it "previews and copies a tokenized request, then generates a link with the same settings" do
    select "Louisiana Department of Health (la_ldh)", from: "Agency"
    choose "Emmy Unpaid Work", allow_label_click: true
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
    choose "Tokenized", allow_label_click: true
    click_button "View as cURL command"
    expect(page).to have_field("cURL command", with: %r{/api/v1/invitations})
    page.execute_script("Object.defineProperty(navigator, 'clipboard', { configurable: true, value: { writeText: async () => { throw new Error('Denied') } } })")
    click_button "Copy cURL command"
    expect(page).to have_no_selector("[role='status']", text: "cURL command copied.")
    expect(find_field("cURL command").evaluate_script("this.value.substring(this.selectionStart, this.selectionEnd)")).to eq(find_field("cURL command").value)

    select "NH DHHS Bureau of Family Assistance (nh_dhhs)", from: "Agency"
    expect(page).to have_no_field("cURL command")
    click_button "View as cURL command"
    expect(page).to have_field("cURL command", with: /case_number/)
    select "Louisiana Department of Health (la_ldh)", from: "Agency"
    expect(page).to have_checked_field("Generic", visible: :all)
    expect(page).to have_no_field("cURL command")
    expect(page).to have_no_button("View as cURL command")
  end

  it "shows an API key setup tooltip for the selected agency" do
    select "Louisiana Department of Health (la_ldh)", from: "Agency"
    choose "Tokenized", allow_label_click: true
    click_button "View as cURL command"
    expect(page).to have_selector("h2", text: "cURL command")
    find("button[aria-label='Set your API key']").hover
    expect(page).to have_selector("[role='tooltip']", text: "Use this command to set your terminal's API key:")
    command = find("[role='tooltip'] code", text: %(export EMMY_TOKEN=$(bin/rails runner "puts User.api_key_for_agency('la_ldh')")), exact_text: true)
    command.click
    expect(page.evaluate_script("window.getSelection().toString()")).to eq(command.text)
    find("button[aria-label='Set your API key']").send_keys(:escape)
    expect(page).to have_no_selector("[role='tooltip']")

    select "NH DHHS Bureau of Family Assistance (nh_dhhs)", from: "Agency"
    click_button "View as cURL command"
    find_field("cURL command").send_keys([ :shift, :tab ])
    expect(page).to have_selector("[role='tooltip'] code", text: %(export EMMY_TOKEN=$(bin/rails runner "puts User.api_key_for_agency('nh_dhhs')")), exact_text: true)
    expect(page).to have_no_selector("[role='tooltip']", text: "la_ldh")
    verify_page(page, title: I18n.t("launcher.title"))
  end
end
