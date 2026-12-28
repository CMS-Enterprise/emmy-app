require "rails_helper"

RSpec.describe "Income verification help", :js, type: :feature do
  include E2e::TestHelpers

  let(:invitation) { create(:cbv_flow_invitation) }

  before do
    visit URI(invitation.to_url).request_uri
    verify_page(page, title: I18n.t("cbv.entries.show.header"))
    find('[data-cbv-entry-page-target="consentCheckbox"]').click
    click_button I18n.t("cbv.entries.show.continue")
    verify_page(page, title: I18n.t("cbv.employer_searches.show.header"))
  end

  it "opens a help topic and returns to the menu with feedback linked to the current page" do
    click_link "Help"

    within("#help-modal") do
      verify_page(page, title: I18n.t("help.index.title"))
      expect(page).to have_link(I18n.t("shared.footer.feedback"), href: feedbacks_path(referer: current_url))
      take_percy_snapshot("Income Verification - help menu")

      click_link I18n.t("help.index.username")
      verify_page(page, title: I18n.t("help.show.username.title"))
      take_percy_snapshot("Income Verification - help topic")

      click_link I18n.t("help.show.go_back")
      verify_page(page, title: I18n.t("help.index.title"))
    end
  end
end
