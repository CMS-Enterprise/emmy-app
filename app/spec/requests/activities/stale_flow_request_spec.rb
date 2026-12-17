require "rails_helper"

RSpec.describe "An in-flight request for an already-replaced flow", type: :request do
  include_context "activity_hub"

  let(:original) { create(:activity_flow_invitation) }
  let(:incoming) { create(:activity_flow_invitation) }
  let(:stale_session) { ActionDispatch::Integration::Session.new(Rails.application) }

  before do
    stale_session.get activities_flow_start_path(token: original.auth_token)
    stale_session.cookies.to_hash.each { |name, value| cookies[name] = value }

    get activities_flow_override_path(token: incoming.auth_token)
    confirmation = Capybara.string(response.body).find("input[name='confirmation']", visible: :all).value
    post activities_flow_override_path(token: incoming.auth_token), params: { confirmation: confirmation }
  end

  it "redirects to the stale tab page instead of resetting the session" do
    stale_session.get activities_flow_entry_path
    expect(stale_session.response.location).to eq(activities_flow_stale_tab_url(client_agency_id: incoming.client_agency_id))
  end

  it "does not clear the session cookie for the stale request" do
    stale_session.get activities_flow_entry_path
    expect(stale_session.response.headers["Set-Cookie"]).to be_nil
  end

  it "does not disturb the active (replacement) session" do
    stale_session.get activities_flow_entry_path
    get activities_flow_entry_path
    expect(response).to have_http_status(:ok)
    expect(session[:flow_id]).to eq(incoming.activity_flows.sole.id)
  end
end
