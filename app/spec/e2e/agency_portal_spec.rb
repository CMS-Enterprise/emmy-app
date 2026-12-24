require "rails_helper"

RSpec.describe "Agency portal guidance", :js, type: :feature do
  include E2e::TestHelpers
  include_context "activity_hub"

  let(:agency) { Rails.application.config.client_agencies["la_ldh"] }
  let(:invitation) { create(:activity_flow_invitation, client_agency_id: agency.id, employment_focused: true) }
  let(:seasonal_guidance) { I18n.t("activities.employment.add_your_work.show.employment_focused.common_questions.seasonal_job.body", agency_ssp_name: agency.agency_ssp_name) }

  before do
    visit URI(invitation.to_url).request_uri
    verify_page(page, title: I18n.t("activities.entries.show.employment_focused.header"))
  end

  it "uses the portal in both help topics" do
    click_link I18n.t("shared.header.help")

    within("#ce-help-modal") do
      verify_page(page, title: I18n.t("activities.help.index.title"))
      click_link I18n.t("activities.help.index.dont_have_any_information")
      verify_page(page, title: I18n.t("activities.help.show.dont_have_any_information.title"))
      expect(page).to have_link(agency.agency_ssp_name, href: agency.agency_ssp_url)
      take_percy_snapshot("Employment reporting - no information help")

      click_link I18n.t("activities.help.show.go_back")
      verify_page(page, title: I18n.t("activities.help.index.title"))
      click_link I18n.t("activities.help.index.running_into_issues")
      verify_page(page, title: I18n.t("activities.help.show.running_into_issues.title"))
      expect(page).to have_link(agency.agency_ssp_name, href: agency.agency_ssp_url, count: 2)
      take_percy_snapshot("Employment reporting - troubleshooting help")
    end
  end

  it "shows collapsed seasonal guidance and links to the portal after timeout" do
    click_link I18n.t("activities.entries.show.employment_focused.get_started")
    verify_page(page, title: I18n.t("activities.employment.add_your_work.show.employment_focused.header"))

    within("#seasonal-job-accordion") do
      expect(page).to have_selector('button[aria-expanded="false"]')
      expect(page).to have_no_text(agency.agency_ssp_name)
      click_button I18n.t("activities.employment.add_your_work.show.seasonal_job_accordion.title")
      expect(page).to have_text(seasonal_guidance)
      expect(page).to have_no_link(agency.agency_ssp_name)
    end
    take_percy_snapshot("Employment reporting - seasonal guidance")

    visit cbv_flow_session_end_path(timeout: true)
    verify_page(page, title: I18n.t("pages.activity_flow_timeout.header"))
    within(".usa-summary-box") do
      expect(page).to have_link(agency.agency_ssp_name, href: agency.agency_ssp_url)
    end
    take_percy_snapshot("Employment reporting - session ended")
  end
end
