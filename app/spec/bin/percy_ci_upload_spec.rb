require "rails_helper"
require "open3"
require "tmpdir"

RSpec.describe "bin/percy_ci_upload" do # rubocop:disable RSpec/DescribeClass
  let(:directory) { Dir.mktmpdir("percy-upload-spec-") }
  let(:archive) { File.join(directory, "archive") }
  let(:summary) { File.join(directory, "summary") }
  let(:selection) { File.join(directory, "selection") }
  let(:snapshot_names) { [ "Example - first", "Example - second" ] }
  let(:captured_names) { snapshot_names }
  let(:resources) { [ { root: true } ] }
  let(:uploaded_names) { snapshot_names }
  let(:build_url) { "https://percy.io/example/web/Emmy/builds/123" }
  let(:result) do
    Open3.capture3(
      { "PATH" => "#{directory}:#{ENV.fetch("PATH")}", "PERCY_SNAPSHOT_SELECTION" => selection,
        "GITHUB_STEP_SUMMARY" => summary, "REVIEW_COMMIT" => "example-commit" },
      RbConfig.ruby, Rails.root.join("bin/percy_ci_upload").to_s, archive
    )
  end

  before do
    FileUtils.mkdir_p(archive)
    File.write(selection, snapshot_names.join("\n") + "\n")
    captured_names.each_with_index do |name, index|
      File.write(File.join(archive, "#{index}.json"), JSON.generate(version: 1, snapshot: { name: name }, resources: resources))
    end
    File.write(File.join(directory, "npm"), <<~RUBY)
      #!#{RbConfig.ruby}
      puts #{uploaded_names.map { |name| "[percy] Snapshot uploaded: #{name}" }.inspect}
      puts "[percy] Finalized build #123: #{build_url}"
    RUBY
    File.chmod(0o700, File.join(directory, "npm"))
  end

  after { FileUtils.remove_entry(directory) }

  it "links to the build after every selected snapshot uploads" do
    _, error, status = result

    expect(status).to be_success, error
    expect(File.read(summary)).to include("[Review in Percy](#{build_url})", "2 snapshots", *snapshot_names)
  end

  context "when the archive has empty resources" do
    let(:resources) { [] }

    it "rejects the archive before replay" do
      output, error, status = result

      expect(status).not_to be_success
      expect(error).to include("Invalid Percy archive entry")
      expect(output).to be_empty
    end
  end

  context "when the archive is missing a selected snapshot" do
    let(:captured_names) { [ snapshot_names.first ] }

    it "fails before replay" do
      output, error, status = result

      expect(status).not_to be_success
      expect(error).to include("Percy archive does not match the selection (1/2 snapshots)")
      expect(output).to be_empty
    end
  end

  context "when Percy finalizes after only some snapshots upload" do
    let(:uploaded_names) { [ snapshot_names.first ] }

    it "fails the step without publishing a review link" do
      _, error, status = result

      expect(status).not_to be_success
      expect(error).to include("Percy did not confirm every selected upload (1/2 snapshots)")
      expect(File).not_to exist(summary)
    end
  end
end
