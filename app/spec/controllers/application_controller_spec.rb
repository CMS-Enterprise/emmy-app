require 'rails_helper'

RSpec.describe ApplicationController, type: :controller do
  controller do
    skip_around_action :switch_locale

    def test_action
      switch_locale do
        render plain: I18n.locale.to_s
      end
    end

    def show
      @agency = current_agency
      render plain: @agency.id
    end
  end

  describe "#alert_enabled?" do
    let(:enabled_alerts) { "none" }

    around do |example|
      stub_environment_variable("ENABLED_ALERTS", enabled_alerts, &example)
    end

    it "does not treat none as an alert identifier" do
      expect(controller.send(:alert_enabled?, :none)).to be(false)
    end

    context "when ENABLED_ALERTS is unset" do
      let(:enabled_alerts) { nil }

      it "defaults to no enabled alerts" do
        expect(controller.send(:alert_enabled?, :none)).to be(false)
        expect(controller.send(:alert_enabled?, :site_alert)).to be(false)
      end
    end

    context "when mixed-case none identifiers appear in a list" do
      let(:enabled_alerts) { " None, site_alert, NONE ,none" }

      it "ignores none regardless of its casing" do
        expect(controller.send(:alert_enabled?, "None")).to be(false)
        expect(controller.send(:alert_enabled?, "NONE")).to be(false)
        expect(controller.send(:alert_enabled?, :none)).to be(false)
      end

      it "preserves real alert identifiers" do
        expect(controller.send(:alert_enabled?, :site_alert)).to be(true)
      end
    end
  end

  describe '#switch_locale' do
    before do
      I18n.default_locale = :en
      routes.draw do
        get 'test_action', to: 'anonymous#test_action'
      end
    end

    it 'sets the locale from the param to the session' do
      get :test_action, params: { locale: 'es' }
      expect(response.body).to eq('es')
      expect(session[:locale]).to eq('es')
    end

    it 'uses session locale when no param provided' do
      get :test_action, params: { locale: 'es' }
      get :test_action
      expect(response.body).to eq('es')
    end

    it 'prefers param over session' do
      get :test_action, params: { locale: 'es' }
      get :test_action, params: { locale: 'en' }
      expect(response.body).to eq('en')
      expect(session[:locale]).to eq('en')
    end

    it 'falls back to default for invalid locales' do
      get :test_action, params: { locale: 'de' }
      expect(response.body).to eq('en')
    end
  end

  describe '#detect_client_agency_from_domain' do
    before do
      routes.draw do
        get 'show', to: 'anonymous#show'
      end
      stub_client_agency_config_value("sandbox", "agency_domain", "sandbox.reportmyincome.org")
    end

    it "identifies the correct agency config based on the domain name" do
      request.host = "sandbox.reportmyincome.org"
      get :show
      expect(response.body).to eq("sandbox")
    end

    it "returns nil when domain does not match a configured client agency" do
      request.host = "unknown.example.org"
      result = controller.send(:client_agency_from_domain)
      expect(result).to be_nil
    end
  end

  describe "#current_agency" do
    let(:sandbox_agency) { Rails.application.config.client_agencies["sandbox"] }

    context "when @current_agency is set" do
      before do
        controller.instance_variable_set(:@current_agency, sandbox_agency)
      end

      it "returns the value for @current_agency" do
        expect(controller.helpers.current_agency).to eq(sandbox_agency)
      end
    end

    context "when a child controller sets a @cbv_flow" do
      let(:cbv_flow) { create(:cbv_flow, cbv_applicant_attributes: attributes_for(:cbv_applicant, :sandbox)) }

      before do
        controller.instance_variable_set(:@cbv_flow, cbv_flow)
      end

      it "sets @current_agency based on that flow's applicant" do
        expect(controller.helpers.current_agency).to eq(sandbox_agency)
      end
    end

    context "when there is a client_agency_id param" do
      before do
        allow(controller).to receive(:params)
          .and_return({ client_agency_id: sandbox_agency.id })
      end

      it "sets @current_agency based on the param" do
        expect(controller.helpers.current_agency).to eq(sandbox_agency)
      end
    end

    context "when there is no other way to determine the current agency other than the domain" do
      before do
        allow(controller).to receive(:client_agency_from_domain)
          .and_return(sandbox_agency.id)
      end

      it "infers it based on the domain name" do
        expect(controller.helpers.current_agency).to eq(sandbox_agency)
      end
    end
  end

  describe "#session_timeout_duration" do
    let(:default_timeout) { Rails.application.config.cbv_session_expires_after }

    it "returns the default without an invitation" do
      expect(controller.send(:session_timeout_duration)).to eq(default_timeout)
    end

    context "with an income invitation timeout" do
      let(:invitation) { create(:cbv_flow_invitation, development_overrides: { session_timeout_minutes: 5 }) }
      let(:flow) { CbvFlow.create_from_invitation(invitation, "device") }

      before do
        session[:flow_id] = flow.id
        session[:flow_type] = "cbv"
      end

      it "reads the timeout from the income invitation" do
        expect(controller.send(:session_timeout_duration)).to eq(5.minutes.to_i)
      end
    end

    context "with an invitation timeout" do
      let(:invitation) { create(:activity_flow_invitation, development_overrides: { session_timeout_minutes: "10" }) }
      let(:flow) { ActivityFlow.create_from_invitation(invitation, "device") }

      before do
        session[:flow_id] = flow.id
        session[:flow_type] = "activity"
      end

      it "reads the timeout from the invitation" do
        expect(controller.send(:session_timeout_duration)).to eq(10.minutes.to_i)
      end

      it "uses the default after switching to an invitation without overrides" do
        next_flow = create(:activity_flow)
        session[:flow_id] = next_flow.id
        expect(controller.send(:session_timeout_duration)).to eq(default_timeout)
      end

      context "outside internal environments" do
        before { allow(Rails.application.config).to receive(:is_internal_environment).and_return(false) }

        it "ignores the stored override" do
          expect(controller.send(:session_timeout_duration)).to eq(default_timeout)
        end
      end
    end
  end

  describe "#nsc_disabled?" do
    it "delegates to Nsc.disabled?" do
      allow(Nsc).to receive(:disabled?).and_return(true)
      expect(controller.send(:nsc_disabled?)).to be true

      allow(Nsc).to receive(:disabled?).and_return(false)
      expect(controller.send(:nsc_disabled?)).to be false
    end
  end

  describe "#show_menu?" do
    context "when the controller is in the cbv namespace" do
      before do
        allow(controller).to receive_messages(
          controller_path: "cbv/employer_searches",
          activity_flow?: false,
          user_signed_in?: false
        )
      end

      it "returns true regardless of sign-in state" do
        expect(controller.send(:show_menu?)).to be(true)
      end
    end

    context "when neither the cbv nor activities flow applies" do
      before do
          allow(controller).to receive_messages(
            controller_path: "households",
            activity_flow?: false
          )
        end

      it "returns true when signed in and not on the home page" do
        allow(controller).to receive_messages(user_signed_in?: true, home_page?: false)
        expect(controller.send(:show_menu?)).to be(true)
      end

      it "returns false when signed out" do
        allow(controller).to receive(:user_signed_in?).and_return(false)
        expect(controller.send(:show_menu?)).to be(false)
      end
    end
  end
end
