require "rails_helper"

RSpec.describe Cbv::ExpiredInvitationsController do
  describe "#show" do
    render_views

    let(:cbv_flow_invitation) { create(:cbv_flow_invitation, :sandbox) }

    it "renders the expired invitation page" do
      get :show, params: { client_agency_id: cbv_flow_invitation.client_agency_id }

      expect(response).to be_successful
      expect(response.body).to include(I18n.t("cbv.expired_invitations.show.title"))
    end

    context "after visiting the launcher or a CE flow" do
      before { session[:flow_type] = "activity" }

      it "uses the income branding regardless of the previous flow" do
        get :show, params: { client_agency_id: cbv_flow_invitation.client_agency_id }

        document = Capybara.string(response.body)
        expect(document).to have_selector(".cbv-header__pilot-name", text: I18n.t("shared.pilot_name"))
        expect(document).to have_title("#{I18n.t('cbv.expired_invitations.show.title')} | #{I18n.t('shared.pilot_name')}", exact: true)
      end
    end
  end
end
