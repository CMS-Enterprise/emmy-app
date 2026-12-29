require "rails_helper"

RSpec.describe Activities::ExpiredInvitationsController, type: :controller do
  include_context "activity_hub"

  render_views

  let(:document) { Capybara.string(response.body) }
  let(:agency) { Rails.application.config.client_agencies["la_ldh"] }
  let(:agency_name) { I18n.t("shared.agency_full_name.#{agency.id}") }
  let(:portal_name) { agency.agency_ssp_name }
  let(:expired_title) { I18n.t("activities.expired_invitations.show.title") }
  let(:visit_agency_label) { I18n.t("activities.expired_invitations.show.visit_agency") }
  let(:body) { I18n.t("activities.expired_invitations.show.body", agency_name: agency_name, agency_ssp_name: portal_name) }

  describe "GET #show" do
    before { get :show, params: { client_agency_id: "la_ldh" } }

    it "renders the design copy with agency-specific instructions" do
      expect(response).to have_http_status(:ok)
      expect(document).to have_selector("h1", text: expired_title)
      expect(document).to have_text(body)
      expect(document).to have_no_selector("p a")
    end

    it "opens the agency website in a new tab with secure link attributes" do
      link = document.find_link(visit_agency_label)

      expect(document).to have_link(visit_agency_label, href: agency.agency_contact_website, target: "_blank")
      expect(link[:rel].split).to contain_exactly("noopener", "noreferrer")
      expect(link["data-controller"]).to eq("expired-invitation")
      expect(link["data-action"]).to eq("click->expired-invitation#trackAgencyWebsiteClick")
    end

    it "uses the Emmy layout" do
      expect(document).to have_selector("title", text: "#{expired_title} | #{I18n.t('shared.pilot_name_hr1_full')}", visible: :all)
    end

    it "uses CE branding without an existing flow session" do
      expect(document).to have_selector(".cbv-header__pilot-name", text: I18n.t("shared.pilot_name_hr1_full"))
      expect(document).to have_link(I18n.t("shared.header.help"))
    end
  end

  context "with an existing Income session" do
    before do
      session[:flow_id] = create(:cbv_flow).id
      session[:flow_type] = :cbv
      get :show, params: { client_agency_id: "la_ldh" }
    end

    it "keeps CE branding and navigation instead of using the Income session" do
      expect(document).to have_selector(".cbv-header__pilot-name", text: I18n.t("shared.pilot_name_hr1_full"))
      expect(document).to have_link(I18n.t("shared.header.help"), href: "#ce-help-modal")
      expect(document).to have_selector("button.usa-menu-btn")
      expect(document).to have_no_selector("#session-timeout-modal", visible: :all)
    end
  end

  context "with an existing session from another agency" do
    before do
      session[:flow_id] = create(:activity_flow).id
      session[:flow_type] = :activity
      get :show, params: { client_agency_id: "la_ldh" }
    end

    it "uses the link's agency and does not show a session timeout modal" do
      expect(document).to have_link(visit_agency_label, href: agency.agency_contact_website)
      expect(document).to have_no_selector("#session-timeout-modal", visible: :all)
    end
  end

  context "without an agency" do
    let(:agency_name) { I18n.t("activities.expired_invitations.show.agency_fallback") }
    let(:portal_name) { I18n.t("shared.agency_ssp_name_fallback", agency_name: I18n.t("shared.agency_fallback")) }

    before { get :show }

    it "renders generic instructions without an empty website link" do
      expect(response).to have_http_status(:ok)
      expect(document).to have_text(body)
      expect(document).to have_no_link(visit_agency_label)
    end
  end

  context "with an agency domain" do
    before do
      request.host = agency.agency_domain
      get :show
    end

    it "uses the domain's agency" do
      expect(document).to have_link(visit_agency_label, href: agency.agency_contact_website)
    end
  end
end
