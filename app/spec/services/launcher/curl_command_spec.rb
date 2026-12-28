require "rails_helper"
require "open3"

RSpec.describe Launcher::CurlCommand do
  subject(:command) { described_class.build(url: url, payload: payload) }

  let(:url) { "https://preview.example.com/api/v1/invitations" }
  let(:payload) do
    { "agency_partner_metadata" => { "first_name" => "O'Neil", "last_name" => "Test $(printf substitution) `printf substitution` $EMMY_TOKEN\nNewline" } }
  end
  let(:token) { "synthetic token with spaces and $metacharacters" }
  let(:shell_script) do
    # Capture the arguments without making an HTTP request.
    "curl() { printf '%s\\0' \"$@\"; }\n#{command}"
  end
  let(:execution) { Open3.capture3({ "EMMY_TOKEN" => token }, "bash", "-c", shell_script) }

  it "expands only the token variable and preserves the endpoint and JSON as shell arguments" do
    stdout, stderr, status = execution
    expect(status).to be_success
    expect(stderr).to be_empty
    expect(stdout.split("\0")).to eq([
      "--request", "POST", url,
      "--header", "Authorization: Bearer #{token}",
      "--header", "Content-Type: application/json",
      "--data-raw", JSON.pretty_generate(payload)
    ])
  end

  context "an endpoint containing shell punctuation" do
    let(:url) { "https://preview.example.com/invitations?example='quoted'&value=$(printf substitution)" }

    it "preserves the URL without shell expansion" do
      stdout, stderr, status = execution
      expect(status).to be_success
      expect(stderr).to be_empty
      expect(stdout.split("\0")[2]).to eq(url)
    end
  end
end
