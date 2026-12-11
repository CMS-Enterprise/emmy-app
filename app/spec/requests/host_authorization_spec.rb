require "rails_helper"

RSpec.describe "Host authorization", type: :request do
  before { host! "api.test.emmy.cms.gov" }

  it "lets the health check through from any host" do
    get "/health"

    expect(response).to have_http_status(:ok)
  end

  [
    "/robots.txt",
    "/health/../robots.txt",
    "/health/test_queueing",
    "/healthz"
  ].each do |path|
    it "blocks #{path} from a host that isn't allowed" do
      get path

      expect(response).to have_http_status(:forbidden)
    end
  end
end
