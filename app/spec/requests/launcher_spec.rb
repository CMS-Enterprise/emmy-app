require "rails_helper"

RSpec.describe "Launcher routes", type: :request do
  describe "GET /launcher" do
    it "loads the launcher" do
      get "/launcher"
      expect(response).to have_http_status(:ok)
    end
  end

  describe "GET /launcher/advanced" do
    it "removes the advanced launcher" do
      expect { Rails.application.routes.recognize_path("/launcher/advanced", method: :get) }.to raise_error(ActionController::RoutingError)
      expect { Rails.application.routes.recognize_path("/launcher/advanced", method: :post) }.to raise_error(ActionController::RoutingError)
    end
  end

  describe "GET /demo" do
    it "redirects to /launcher" do
      get "/demo"
      expect(response).to redirect_to("/launcher")
    end
  end
end
