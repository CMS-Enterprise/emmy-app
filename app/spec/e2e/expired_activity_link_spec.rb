require "rails_helper"

RSpec.describe "Expired CE links", :js, type: :feature do
  include E2e::TestHelpers
  include_context "activity_hub"

  let(:invitation) { create(:activity_flow_invitation) }
  let(:agency) { Rails.application.config.client_agencies[invitation.client_agency_id] }
  let(:agency_name) { I18n.t("shared.agency_full_name.#{agency.id}") }
  let(:benefit) { I18n.t("shared.benefit.#{agency.id}") }
  let(:expired_title) { I18n.t("activities.expired_invitations.show.title") }
  let(:expired_body) { I18n.t("activities.expired_invitations.show.body", agency_name: agency_name, agency_ssp_name: agency.agency_ssp_name) }

  context "when a report has been submitted" do
    let(:invitation) { create(:activity_flow_invitation, client_agency_id: "la_ldh") }

    before { create(:activity_flow, activity_flow_invitation: invitation, completed_at: Time.current) }

    it "shows the expired-link page on revisiting the invitation" do
      visit URI(invitation.to_url).request_uri
      verify_page(page, title: expired_title)

      expect(page).to have_link(I18n.t("activities.expired_invitations.show.visit_agency"), href: agency.agency_contact_website)
      expect(page).to have_text(expired_body)
      expect(page).to have_no_selector("main p a")
      expect(page).to have_no_selector("#session-timeout-modal", visible: :all)
    end
  end

  context "when the invitation is manually expired" do
    before { invitation.update!(expires_at: 1.second.ago) }

    it "shows the expired-link page" do
      visit URI(invitation.to_url).request_uri
      verify_page(page, title: expired_title)

      expect(page).to have_current_path(activities_flow_expired_invitation_path(client_agency_id: invitation.client_agency_id))
      take_percy_snapshot("Community Engagement - expired link")
    end
  end

  context "when another session submits a single-use invitation" do
    before do
      allow(Rails.application.config.client_agencies["sandbox"]).to receive(:allow_activity_invitation_reuse).and_return(false)
      visit activities_flow_start_path(token: invitation.auth_token)
      verify_page(page, title: I18n.t("activities.entries.show.title", benefit: "Medicaid"))
      click_link I18n.t("activities.entries.show.continue")
      verify_page(page, title: I18n.t("activities.hub.title"))
      create(:activity_flow, activity_flow_invitation: invitation, completed_at: Time.current)
    end

    it "shows the expired-link page as soon as the user tries to add education" do
      within("[data-activity-type='education']") do
        click_button I18n.t("activities.hub.add")
      end

      verify_page(page, title: expired_title)
      expect(page).to have_current_path(activities_flow_expired_invitation_path(client_agency_id: invitation.client_agency_id))
    end
  end

  context "when an unsubmitted session ends with a valid link" do
    it "shows the existing timeout page and allows the link to be reused" do
      visit URI(invitation.to_url).request_uri
      verify_page(page, title: I18n.t("activities.entries.show.title", benefit: benefit))

      visit cbv_flow_session_end_path(timeout: true)
      verify_page(page, title: I18n.t("pages.activity_flow_timeout.header"))
      expect(page).to have_no_text(expired_title)
      take_percy_snapshot("Community Engagement - session ended")

      visit URI(invitation.to_url).request_uri
      verify_page(page, title: I18n.t("activities.entries.show.title", benefit: benefit))
    end
  end
end
