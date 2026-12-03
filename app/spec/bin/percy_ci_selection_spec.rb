require "rails_helper"
require "open3"
require "ripper"
require "tmpdir"

RSpec.describe "bin/percy_ci_selection" do # rubocop:disable RSpec/DescribeClass
  let(:directory) { Dir.mktmpdir("percy-selection-spec-") }
  let(:event_env) { { "GITHUB_EVENT_NAME" => "workflow_dispatch" } }
  let(:selector) { Rails.root.join("bin/percy_ci_selection").to_s }
  let(:selection_path) { File.join(directory, "percy-snapshots.txt") }
  let(:output_path) { File.join(directory, "output") }
  let(:selected_names) { File.readlines(selection_path, chomp: true) }
  let(:result) do
    Open3.capture3(
      event_env.merge("RUNNER_TEMP" => directory, "GITHUB_OUTPUT" => output_path),
      RbConfig.ruby, selector
    )
  end

  after { FileUtils.remove_entry(directory) }

  it "includes every configured E2E checkpoint in the baseline selection" do
    declared_count = Dir.glob(Rails.root.join("spec/e2e/**/*_spec.rb")).sum do |path|
      Ripper.lex(File.read(path)).count { |_, type, token| type == :on_ident && token == "take_percy_snapshot" }
    end

    _, error, status = result

    expect(status).to be_success, error
    expect(selected_names.size).to eq(declared_count)
  end

  context "with a temporary snapshot catalog" do
    let(:selector) { File.join(directory, "bin/percy_ci_selection") }
    let(:snapshot_name) { "Example - review" }
    let(:snapshot_names) { [ snapshot_name ] }
    let(:config) do
      <<~YAML
        groups:
          Example:
            - app/app/views/example/
        representatives:
          - #{snapshot_name}
      YAML
    end

    before do
      FileUtils.mkdir_p([ File.join(directory, "bin"), File.join(directory, "config"), File.join(directory, "spec/e2e") ])
      FileUtils.cp(Rails.root.join("bin/percy_ci_selection"), selector)
      File.write(File.join(directory, "config/percy_snapshots.yml"), config)
      File.write(File.join(directory, "spec/e2e/example_spec.rb"), snapshot_names.map { |name| "take_percy_snapshot(#{name.inspect})\n" }.join)
    end

    it "writes the baseline selection for a mapped checkpoint" do
      expect(result.last).to be_success
      expect(selected_names).to eq([ snapshot_name ])
    end

    context "with an unmapped snapshot prefix" do
      let(:snapshot_name) { "Another flow - review" }

      it "reports which group needs to be configured" do
        _, error, status = result

        expect(status.exitstatus).to eq(1)
        expect(error).to include("Unknown Percy snapshot groups: Another flow")
      end
    end

    context "with a pull request" do
      let(:config) { File.read(Rails.root.join("config/percy_snapshots.yml")) }
      let(:representatives) { YAML.safe_load(config).fetch("representatives") }
      let(:snapshot_name) { "Community Engagement - session ended" }
      let(:snapshot_names) { representatives + [ snapshot_name ] }
      let(:changed_paths) { [ "app/app/views/pages/activity_flow_timeout.html.erb" ] }
      let(:event_path) { File.join(directory, "event.json") }
      let(:summary_path) { File.join(directory, "summary") }
      let(:event_env) do
        { "GITHUB_EVENT_NAME" => "pull_request", "GITHUB_EVENT_PATH" => event_path,
          "GITHUB_STEP_SUMMARY" => summary_path, "PATH" => "#{directory}:#{ENV.fetch("PATH")}" }
      end

      before do
        File.write(event_path, JSON.generate(pull_request: { base: { sha: "base" }, head: { sha: "head" } }))
        File.write(File.join(directory, "git"), <<~RUBY)
          #!#{RbConfig.ruby}
          print #{changed_paths.inspect}.join("\\0"), "\\0"
        RUBY
        File.chmod(0o700, File.join(directory, "git"))
      end

      it "selects the Community Engagement checkpoints for a timeout view" do
        expect(result.last).to be_success
        expect(selected_names).to match_array(snapshot_names.grep(/\ACommunity Engagement - /))
      end

      context "with shared CSS" do
        let(:changed_paths) { super() + [ "app/app/assets/stylesheets/application.postcss.css" ] }

        it "adds the representatives" do
          expect(result.last).to be_success
          expect(selected_names).to match_array(snapshot_names)
        end
      end

      context "with changes outside the configured UI paths" do
        let(:changed_paths) { [ "app/Gemfile" ] }

        before { FileUtils.touch(output_path) }

        it "reports the skip without selecting snapshots" do
          expect(result.last).to be_success
          expect(File.read(summary_path)).to include("The PR diff has no files in the configured UI paths.")
          expect(File.read(output_path)).to be_empty
          expect(File).not_to exist(selection_path)
        end
      end
    end
  end
end
