require "rails_helper"
require "tmpdir"
require "open3"

RSpec.describe "bin/percy" do # rubocop:disable RSpec/DescribeClass
  let(:directory) { Dir.mktmpdir("percy-spec-") }
  let(:local_env) { "PERCY_TOKEN=local-token\nPERCY_TEST_UNRELATED=local-setting\n" }
  let(:test_env) { nil }
  let(:exported_token) { nil }
  let(:result) do
    output, = Open3.capture2(
      { "PATH" => "#{directory}:#{ENV.fetch("PATH")}",
        "PERCY_TOKEN" => exported_token, "PERCY_TEST_UNRELATED" => nil },
      RbConfig.ruby, Rails.root.join("bin/percy").to_s,
      "exec", "--", "bin/rspec", "spec/e2e", chdir: directory
    )
    JSON.parse(output)
  end

  before do
    File.write(File.join(directory, ".env.local"), local_env) if local_env
    File.write(File.join(directory, ".env.test.local"), test_env) if test_env
    File.write(File.join(directory, "percy"), <<~RUBY)
      #!#{RbConfig.ruby}
      require "json"
      puts JSON.generate(token: ENV["PERCY_TOKEN"], unrelated: ENV["PERCY_TEST_UNRELATED"], arguments: ARGV)
    RUBY
    File.chmod(0o700, File.join(directory, "percy"))
  end

  after { FileUtils.remove_entry(directory) }

  it "loads the local token and forwards arguments without loading other settings" do
    expect(result).to eq(
      "token" => "local-token", "unrelated" => nil,
      "arguments" => [ "exec", "--", "bin/rspec", "spec/e2e" ]
    )
  end

  context "with a test-specific token" do
    let(:test_env) { "PERCY_TOKEN=test-token\n" }

    it "uses the test token" do
      expect(result.fetch("token")).to eq("test-token")
    end

    context "with an exported token" do
      let(:exported_token) { "exported-token" }

      it "uses the exported token" do
        expect(result.fetch("token")).to eq(exported_token)
      end
    end
  end

  context "without local env files" do
    let(:local_env) { nil }

    it "starts Percy without a token" do
      expect(result).to include("token" => nil, "arguments" => [ "exec", "--", "bin/rspec", "spec/e2e" ])
    end
  end
end
