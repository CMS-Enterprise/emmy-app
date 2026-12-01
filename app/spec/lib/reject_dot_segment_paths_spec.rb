require "rails_helper"

RSpec.describe RejectDotSegmentPaths do
  let(:downstream) { ->(_env) { [ 200, { "content-type" => "text/plain" }, [ "ok" ] ] } }
  let(:request) { Rack::MockRequest.new(described_class.new(downstream)) }

  def status_for(path)
    request.get("", "PATH_INFO" => path).status
  end

  [
    "/health/../assets/application.js",
    "/health/../robots.txt",
    "/health/../up",
    "/health/%2e%2e/up",
    "/health/%2E%2E/up",
    "/health/..;/up",
    "/health%2f..%2fup",
    "/health/.%2e/up",
    "/health/./up",
    "/health\\..\\up",
    "/.."
  ].each do |path|
    it "rejects #{path}" do
      expect(status_for(path)).to eq(400)
    end
  end

  [
    "/",
    "/health",
    "/health/test_queueing",
    "/assets/application-abc123.js",
    "/robots.txt",
    "/cbv/entry",
    "/files/report..pdf",
    "/files/.well-known",
    "/a...b"
  ].each do |path|
    it "allows #{path}" do
      expect(status_for(path)).to eq(200)
    end
  end

  it "blocks the FFS-5119 repro through the full Rails stack" do
    app_request = Rack::MockRequest.new(Rails.application)

    expect(app_request.get("", "PATH_INFO" => "/health/../robots.txt").status).to eq(400)
    expect(app_request.get("/robots.txt").status).to eq(200)
  end

  it "runs before host authorization and static file serving" do
    stack = Rails.application.middleware.map(&:klass)
    position = stack.index(described_class)

    expect(position).not_to be_nil
    expect(position).to be < stack.index(ActionDispatch::HostAuthorization)
    expect(position).to be < stack.index(ActionDispatch::Static)
  end
end
