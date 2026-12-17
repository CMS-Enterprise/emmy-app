require "rails_helper"
require "tmpdir"
require "open3"

RSpec.describe "bin/will-deploy" do # rubocop:disable RSpec/DescribeClass
  let(:directory) { Dir.mktmpdir("will-deploy-spec-") }
  let(:origin) { File.join(directory, "origin.git") }
  let(:checkout) { File.join(directory, "checkout") }
  let(:stubs) { File.join(directory, "stubs") }
  let(:git_env) do
    { "GIT_CONFIG_GLOBAL" => File.join(directory, "gitconfig"), "GIT_CONFIG_NOSYSTEM" => "1" }
  end
  let(:pull_request_labels) do
    { "20" => [ "release: ce" ], "21" => [ "dependencies", "release: other" ], "22" => [ "release: skip" ] }
  end
  let(:arguments) { [ "--non-interactive", "--tier", "major", "--output", File.join(directory, "message.md") ] }
  let(:stdin) { "" }
  let(:result) do
    stdout, stderr, status = Open3.capture3(
      git_env.merge("PATH" => "#{stubs}:#{ENV.fetch("PATH")}"),
      RbConfig.ruby, Rails.root.join("bin/will-deploy").to_s, *arguments,
      stdin_data: stdin, chdir: checkout
    )
    { stdout: stdout, stderr: stderr, status: status }
  end

  def git(*args, chdir: checkout)
    _, stderr, status = Open3.capture3(git_env, "git", *args, chdir: chdir)
    raise "git #{args.join(' ')} failed: #{stderr}" unless status.success?
  end

  def commit(subject, author)
    git("commit", "--quiet", "--allow-empty", "-m", subject, "--author", author)
  end

  def write_stub(name, body)
    path = File.join(stubs, name)
    File.write(path, "#!#{RbConfig.ruby}\n#{body}")
    File.chmod(0o700, path)
  end

  def read_checkout(path)
    File.read(File.join(checkout, path))
  end

  before do
    File.write(git_env["GIT_CONFIG_GLOBAL"], "[user]\n\tname = Spec\n\temail = spec@example.com\n")
    FileUtils.mkdir_p([ File.join(checkout, "app"), stubs ])
    git("init", "--quiet", "--bare", "-b", "main", origin, chdir: directory)
    git("init", "--quiet", "-b", "main")
    git("remote", "add", "origin", origin)
    File.write(File.join(checkout, "app", "version.txt"), "0.22.0\n")
    File.write(File.join(checkout, "code.json"), %({\n  "version": "0.22.0"\n}\n))
    File.write(File.join(checkout, "CHANGELOG.md"), "# Changelog\n\n## 0.22.0\n\n- Old\n")
    git("add", ".")
    commit("Release v0.22.0 (#19)", "Jane <jane@example.com>")
    git("tag", "v0.22.0")
    commit("FFS-1234: Add help modal (#20)", "Jane <jane@example.com>")
    commit("Bump rack from 3.1.0 to 3.1.1 (#21)", "dependabot[bot] <bot@example.com>")
    commit("Fix typo in README (#22)", "Jane <jane@example.com>")
    git("push", "--quiet", "origin", "main", "--tags")
    write_stub("curl", %(puts '{"status":"ok","version":"0.22.0"}'\n))
    write_stub("gh", <<~RUBY)
      require "json"
      puts JSON.generate(JSON.parse(#{pull_request_labels.to_json.inspect}).fetch(ARGV[2], []))
    RUBY
    write_stub("pbcopy", %(File.write(#{File.join(directory, "clipboard").inspect}, $stdin.read)\n))
  end

  after { FileUtils.remove_entry(directory) }

  context "when every PR has one release label" do
    it "succeeds" do
      expect(result[:status]).to be_success
    end

    it "bumps version.txt" do
      result
      expect(read_checkout("app/version.txt")).to eq("0.23.0\n")
    end

    it "bumps code.json" do
      result
      expect(read_checkout("code.json")).to include(%("version": "0.23.0"))
    end

    it "adds a changelog entry with the tier, the labeled changes, and no skipped changes" do
      result
      expect(read_checkout("CHANGELOG.md")).to eq(<<~MARKDOWN)
        # Changelog

        ## 0.23.0

        Release tier: MAJOR

        ### Emmy Income only user facing changes
        - No changes, nothing to review!

        ### Emmy CE only user facing changes
        - Add help modal [(#20)](https://github.com/CMS-Enterprise/emmy-app/pull/20) - Jane [[FFS-1234]](https://jiraent.cms.gov/browse/FFS-1234)

        ### Other/Maintenance (Not user facing)
        - Bump rack

        ## 0.22.0

        - Old
      MARKDOWN
    end

    it "writes the deploy message to the output file and stdout" do
      stdout = result[:stdout]
      expect(File.read(File.join(directory, "message.md"))).to eq(stdout)
    end

    it "does not copy to the clipboard" do
      result
      expect(File.exist?(File.join(directory, "clipboard"))).to be(false)
    end
  end

  context "when a PR has no release label" do
    let(:pull_request_labels) { { "20" => [ "release: ce" ], "21" => [ "dependencies" ], "22" => [] } }

    it "fails" do
      expect(result[:status]).not_to be_success
    end

    it "lists each unlabeled PR" do
      expect(result[:stderr]).to include("/pull/21): Add one release label", "/pull/22): Add one release label")
    end

    it "leaves the release files unchanged" do
      result
      expect(read_checkout("app/version.txt")).to eq("0.22.0\n")
    end
  end

  context "when a commit has no PR number" do
    before do
      commit("Hotfix pushed directly", "Jane <jane@example.com>")
      git("push", "--quiet", "origin", "main")
    end

    it "lists the commit" do
      expect(result[:stderr]).to include("Hotfix pushed directly - Jane (https://github.com/CMS-Enterprise/emmy-app/commit/")
    end
  end

  context "with --non-interactive and no --tier" do
    let(:arguments) { [ "--non-interactive" ] }

    it "fails with a usage message" do
      expect(result[:stderr]).to include("--tier is required with --non-interactive")
    end
  end

  context "when run interactively" do
    let(:arguments) { [] }
    let(:stdin) { "s\ne\npatch\n" }

    it "bumps the last digit for the prompted patch tier" do
      result
      expect(read_checkout("app/version.txt")).to eq("0.22.1\n")
    end

    it "uses the prompted categories and auto-categorizes bot commits" do
      result
      expect(read_checkout("CHANGELOG.md")).to include(
        "### Emmy CE only user facing changes\n- Add help modal",
        "### Other/Maintenance (Not user facing)\n- Bump rack\n\n## 0.22.0"
      )
    end

    it "copies the deploy message to the clipboard" do
      stdout = result[:stdout]
      expect(File.read(File.join(directory, "clipboard"))).to eq(stdout)
    end
  end
end
