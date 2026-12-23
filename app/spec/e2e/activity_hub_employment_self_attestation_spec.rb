require "rails_helper"

RSpec.describe "e2e Employment self-attestation review flow", :js, type: :feature do
  include E2e::TestHelpers
  include_context "activity_hub"

  around do |ex|
    override_supported_providers([ :argyle ]) do
      e2e = E2e::MockingService.new(server_url: URI(page.server_url))
      e2e.use_recording("e2e_activity_flow", &ex)
    end
  end

  it "supports editing an employment activity through the full flow" do # rubocop:disable RSpec/ExampleLength,RSpec/MultipleExpectations
    visit URI(root_url).request_uri
    applicant = create(:cbv_applicant, first_name: "Example", last_name: "Member")
    invitation = create(:activity_flow_invitation, client_agency_id: "sandbox", verification_range: "last_12_complete_months", cbv_applicant: applicant)
    visit activities_flow_start_path(token: invitation.auth_token)
    click_link I18n.t("activities.entries.show.continue")
    verify_page(page, title: I18n.t("activities.hub.title"))

    flow = ActivityFlow.last
    expect(page).to have_selector("p",
      text: "#{I18n.t("activities.hub.months_required_label")} #{I18n.t("activities.hub.months_required_any", count: flow.required_month_count)}",
      normalize_ws: true)
    flow.update!(employment_focused: true)
    flow.set_required_month_count!(2)
    expect(flow.reporting_months.size).to eq(12)
    first_selected_month = flow.reporting_months.first
    unselected_month = flow.reporting_months.second
    second_selected_month = flow.reporting_months.last
    first_selected_month_label = I18n.l(first_selected_month, format: :month_year)
    unselected_month_label = I18n.l(unselected_month, format: :month_year)
    second_selected_month_label = I18n.l(second_selected_month, format: :month_year)
    first_selected_month_name = I18n.l(first_selected_month, format: :month)
    second_selected_month_name = I18n.l(second_selected_month, format: :month)

    # --- Step 1: Create a new employment activity ---
    within("[data-activity-type='employment']") do
      click_button I18n.t("activities.hub.add")
    end

    # Add your work page
    verify_page(page, title: I18n.t("activities.employment.add_your_work.show.employment_focused.header"))
    expect(page).to have_text(I18n.t("activities.employment.add_your_work.show.employment_focused.description"))
    expect(page).to have_no_selector("[data-controller='activity-flow-header']")
    click_button I18n.t("continue")
    expect(page).to have_content(I18n.t("shared.next_path.notice_no_answer"))
    find("label[for='add_work_method_connect_automatically']").click
    click_button I18n.t("continue")

    # Employer search page
    verify_page(page, title: I18n.t("activities.income.employer_searches.show.header"))
    take_percy_snapshot("Employment reporting - employer search")
    find('.usa-input[type="search"]').fill_in with: "blahblahblah"
    click_button I18n.t("activities.income.employer_searches.show.search")
    verify_page(page, title: I18n.t("activities.income.employer_searches.show.search_results_header"))
    take_percy_snapshot("Employment reporting - employer search results")
    login_help = "activities.income.employer_searches.common_questions.payroll_login_issues"
    click_button I18n.t("#{login_help}.title")
    click_link I18n.t("#{login_help}.manual_entry.link")

    verify_page(page, title: I18n.t("activities.employment_info.title"))
    fill_in I18n.t("activities.employment_info.employer_name"), with: "Gainesville Wrecking"
    fill_in I18n.t("activities.employment_info.street_address"), with: "942 W Harlan Ave"
    fill_in I18n.t("activities.employment_info.city"), with: "Gainesville"
    fill_in I18n.t("activities.employment_info.state"), with: "Florida"
    find(".usa-combo-box__list-option", text: "Florida (FL)").click
    fill_in I18n.t("activities.employment_info.zip_code"), with: "32611"
    fill_in I18n.t("activities.employment_info.contact_name"), with: "Donny Spears"
    fill_in I18n.t("activities.employment_info.contact_email"), with: "donny@gainesvillewrecking.com"
    fill_in I18n.t("activities.employment_info.contact_phone_number"), with: "(415) 344-8009"
    click_button I18n.t("activities.employment_info.continue")

    # Month selection
    month_selection_title = I18n.t(
      "activities.employment.month_selections.edit.title",
      employer_name: "Gainesville Wrecking"
    )
    verify_page(page, title: month_selection_title)
    take_percy_snapshot("Employment - self-attested month selection")
    click_button I18n.t("activities.employment.month_selections.edit.continue")
    expect(page).to have_selector(".usa-alert--error",
      text: I18n.t("activities.employment.month_selections.edit.error_body"))

    [ first_selected_month_label, second_selected_month_label ].each do |month_label|
      find("label", text: month_label, exact_text: true).click
    end
    click_button I18n.t("activities.employment.month_selections.edit.continue")

    # Hours input for the first selected month
    monthly_details_title = I18n.t(
      "activities.employment.hours_input.heading",
      organization: "Gainesville Wrecking"
    )
    expect(page).to have_selector(".month-indicator", text:
      [
        I18n.t(
          "activities.employment.hours_input.month_indicator",
          current: 1,
          total: 2
        ),
        first_selected_month_name
      ].join(" "),
      normalize_ws: true
    )
    verify_page(page, title: monthly_details_title)

    page.go_back
    verify_page(page, title: month_selection_title)
    [ first_selected_month_label, second_selected_month_label ].each do |month_label|
      expect(page).to have_field(month_label, checked: true, visible: :all)
    end
    expect(page).to have_field(unselected_month_label, checked: false, visible: :all)
    click_button I18n.t("activities.employment.month_selections.edit.continue")

    verify_page(page, title: monthly_details_title)
    fill_in I18n.t("activities.employment.hours_input.gross_income_label", month: first_selected_month_name), with: "500"
    fill_in I18n.t("activities.employment.hours_input.hours_label", month: first_selected_month_name), with: "40"
    click_button I18n.t("activities.employment.hours_input.continue")

    # Both month forms share a heading; wait for the second month before Axe runs.
    expect(page).to have_selector(".month-indicator", text:
      [
        I18n.t(
          "activities.employment.hours_input.month_indicator",
          current: 2,
          total: 2
        ),
        second_selected_month_name
      ].join(" "),
      normalize_ws: true
    )
    verify_page(page, title: monthly_details_title)
    fill_in I18n.t("activities.employment.hours_input.gross_income_label", month: second_selected_month_name), with: "300"
    fill_in I18n.t("activities.employment.hours_input.hours_label", month: second_selected_month_name), with: "20"
    click_button I18n.t("activities.employment.hours_input.continue")

    # Document upload page
    verify_page(
      page,
      title: I18n.t("activities.document_uploads.new.title", name: "Gainesville Wrecking")
    )
    take_percy_snapshot("Document upload - self-attested employment")
    click_button I18n.t("activities.document_uploads.new.continue")
    click_button I18n.t("activities.document_uploads.new.empty_confirmation.continue")

    # Review page
    verify_page(page, title: I18n.t("activities.employment.review.title", employer_name: "Gainesville Wrecking"))
    expect(page).to have_content "$500"
    expect(page).to have_content "40"
    expect(page).to have_content "$300"
    expect(page).to have_content "20"
    expect(page).to have_no_content unselected_month_label

    # --- Step 2: Edit all employer info fields from the review page ---
    # The review page has multiple "Edit" links; target the one next to the employer info heading
    within(".activity-review-edit-header", text: I18n.t("activities.employment.review.employer_info")) do
      edit_link = find("a.usa-link", text: I18n.t("activities.hub.edit"), exact_text: true)
      expect(edit_link["aria-label"]).to eq(
        I18n.t("activities.employment.review.edit_employer", employer_name: "Gainesville Wrecking")
      )
      edit_link.click
    end

    verify_page(page, title: I18n.t("activities.employment_info.edit_title"))

    expect(page).to have_field(I18n.t("activities.employment_info.employer_name"), with: "Gainesville Wrecking")

    fill_in I18n.t("activities.employment_info.employer_name"), with: "Updated Employer"
    fill_in I18n.t("activities.employment_info.street_address"), with: "123 New Street"
    fill_in I18n.t("activities.employment_info.city"), with: "Tampa"
    fill_in I18n.t("activities.employment_info.state"), with: "Texas"
    find(".usa-combo-box__list-option", text: "Texas (TX)").click
    fill_in I18n.t("activities.employment_info.zip_code"), with: "75001"
    fill_in I18n.t("activities.employment_info.contact_name"), with: "Jane Smith"
    fill_in I18n.t("activities.employment_info.contact_email"), with: "jane@updatedemployer.com"
    fill_in I18n.t("activities.employment_info.contact_phone_number"), with: "(555) 123-4567"
    click_button I18n.t("activities.hub.save")

    # Review page (creation flow — button should say "Save and add to my report")
    verify_page(page, title: I18n.t("activities.employment.review.title", employer_name: "Updated Employer"))
    expect(page).to have_content "Jane Smith"

    # --- Step 3: Edit a single month from the review page ---
    # Month edit links are inside the table; the employer edit link is outside the table
    month_edit_links = all("table a", text: I18n.t("activities.community_service.review.edit"))
    month_edit_links.first.click

    updated_monthly_details_title = I18n.t(
      "activities.employment.hours_input.heading",
      organization: "Updated Employer"
    )
    verify_page(page, title: updated_monthly_details_title)
    fill_in I18n.t("activities.employment.hours_input.gross_income_label", month: first_selected_month_name), with: ""
    fill_in I18n.t("activities.employment.hours_input.hours_label", month: first_selected_month_name), with: "10"
    click_button I18n.t("activities.hub.save")

    expect(page).to have_selector(".usa-alert--info")
    verify_page(page, title: updated_monthly_details_title)
    reporting_for = find("div", text: I18n.t("activities.reporting_for.text_html", name: "Example Member"), exact_text: true)
    banner = find(".usa-alert--info")
    expect(banner.native.rect.y + banner.native.rect.height).to be <= reporting_for.native.rect.y

    fill_in I18n.t("activities.employment.hours_input.gross_income_label", month: first_selected_month_name), with: "0"
    fill_in I18n.t("activities.employment.hours_input.hours_label", month: first_selected_month_name), with: "-1"
    click_button I18n.t("activities.hub.save")
    expect(page).to have_selector("#employment_activity_month_hours.usa-input--error:focus")
    verify_page(page, title: updated_monthly_details_title)

    fill_in I18n.t("activities.employment.hours_input.gross_income_label", month: first_selected_month_name), with: "600"
    fill_in I18n.t("activities.employment.hours_input.hours_label", month: first_selected_month_name), with: "45"
    click_button I18n.t("activities.hub.save")

    verify_page(page, title: I18n.t("activities.employment.review.title", employer_name: "Updated Employer"))
    within("tr", text: first_selected_month_label) do
      expect(page).to have_selector("td", exact_text: "$600.00")
      expect(page).to have_selector("td", exact_text: "45")
    end
    click_button I18n.t("activities.employment.review.save")

    verify_page(page, title: I18n.t("activities.employment.add_your_work.add_jobs.header"))
    expect(page).to have_content(I18n.t("activities.employment.add_your_work.add_jobs.job_manual", name: "Updated Employer"))
    find("label[for='additional_jobs_false']").click
    click_button I18n.t("activities.employment.add_your_work.add_jobs.submit")
    verify_page(page, title: I18n.t("activities.activities.employment_focused_review.header"))
  end
end
