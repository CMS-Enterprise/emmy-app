require "rails_helper"

RSpec.describe Activities::HelpController, type: :controller do
  render_views

  let(:agency) { Rails.application.config.client_agencies["la_ldh"] }
  let(:topic) { "dont_have_any_information" }
  let(:rendered) { Capybara.string(response.body) }
  let(:agency_name) { I18n.t("shared.agency_full_name.#{agency.id}") }
  let(:portal_name) { agency.agency_ssp_name }
  let(:intro) { I18n.t("activities.help.show.dont_have_any_information.intro_html", agency_name: agency_name, agency_ssp_link: portal_name) }

  before do
    # Help is a Turbo Frame fragment, without a document title or h1.
    allow(self).to receive(:should_check_title?).and_return(false)
    request.headers["Turbo-Frame"] = "ce_help_modal_content"
    get :show, params: { topic: topic, client_agency_id: agency.id }
  end

  it "names the portal and the agency separately" do
    expect(rendered).to have_text(intro)
    expect(rendered).to have_link(agency.agency_ssp_name, href: agency.agency_ssp_url)
  end

  context "with troubleshooting advice" do
    let(:topic) { "running_into_issues" }

    it "uses the portal name and URL in both references" do
      expect(rendered).to have_link(agency.agency_ssp_name, href: agency.agency_ssp_url, count: 2)
    end
  end

  context "without portal configuration" do
    let(:portal_name) { I18n.t("shared.agency_ssp_name_fallback", agency_name: agency_name) }

    let(:agency) do
      Rails.application.config.client_agencies["la_ldh"].tap do |config|
        allow(config).to receive_messages(agency_ssp_name: nil, agency_ssp_url: nil)
      end
    end

    it "uses the full agency name without a portal link" do
      expect(rendered).to have_text(intro)
      expect(rendered).to have_no_link(portal_name)
    end
  end
end
