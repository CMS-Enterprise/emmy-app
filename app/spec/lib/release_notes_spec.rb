require "rails_helper"
require "tmpdir"

RSpec.describe ReleaseNotes do
  describe ".linkify_jira" do
    subject(:linked) { described_class.linkify_jira(text) }

    context "with a bare ticket number" do
      let(:text) { "1234: Foo bar baz" }

      it { is_expected.to eq("Foo bar baz [[FFS-1234]](https://jiraent.cms.gov/browse/FFS-1234)") }
    end

    context "with an FFS prefix and colon" do
      let(:text) { "FFS-1234: Foo bar baz" }

      it { is_expected.to eq("Foo bar baz [[FFS-1234]](https://jiraent.cms.gov/browse/FFS-1234)") }
    end

    context "with an FFS prefix and no colon" do
      let(:text) { "FFS-1234 Foo bar baz" }

      it { is_expected.to eq("Foo bar baz [[FFS-1234]](https://jiraent.cms.gov/browse/FFS-1234)") }
    end

    context "with a subtask suffix" do
      let(:text) { "FFS-1234-3: Foo bar baz" }

      it { is_expected.to eq("Foo bar baz [[FFS-1234]](https://jiraent.cms.gov/browse/FFS-1234)") }
    end

    context "with a ticket and a PR number" do
      let(:text) { "FFS-1234-3: Foo bar baz (#123)" }

      it "links both" do
        expect(linked).to eq(
          "Foo bar baz [(#123)](https://github.com/CMS-Enterprise/emmy-app/pull/123) " \
          "[[FFS-1234]](https://jiraent.cms.gov/browse/FFS-1234)"
        )
      end
    end

    context "with a bracketed ticket" do
      let(:text) { "[FFS-4505] add hawaii to sandbox access (#1834) - iannorriswork" }

      it "links both" do
        expect(linked).to eq(
          "add hawaii to sandbox access [(#1834)](https://github.com/CMS-Enterprise/emmy-app/pull/1834) " \
          "- iannorriswork [[FFS-4505]](https://jiraent.cms.gov/browse/FFS-4505)"
        )
      end
    end

    context "without a ticket" do
      let(:text) { "Add AI disclosure to autofix PRs (#1866) - Ben Calegari" }

      it "links only the PR" do
        expect(linked).to eq(
          "Add AI disclosure to autofix PRs [(#1866)](https://github.com/CMS-Enterprise/emmy-app/pull/1866) - Ben Calegari"
        )
      end
    end
  end

  describe ".next_version" do
    context "with a major tier" do
      it { expect(described_class.next_version("0.22.3", "major")).to eq("0.23.0") }
    end

    context "with a minor tier" do
      it { expect(described_class.next_version("0.22.3", "minor")).to eq("0.22.4") }
    end

    context "with a patch tier" do
      it { expect(described_class.next_version("0.22.3", "patch")).to eq("0.22.4") }
    end

    context "with an unknown tier" do
      it { expect { described_class.next_version("0.22.3", "huge") }.to raise_error(ArgumentError) }
    end

    context "with an invalid version" do
      it { expect { described_class.next_version("v0.22", "patch") }.to raise_error(ArgumentError) }
    end
  end

  describe ".default_tier" do
    context "with user facing changes" do
      it { expect(described_class.default_tier([ "change" ])).to eq("major") }
    end

    context "without user facing changes" do
      it { expect(described_class.default_tier([])).to eq("minor") }
    end
  end

  describe ".release_label_error" do
    subject { described_class.release_label_error(labels) }

    context "with one release label among other labels" do
      let(:labels) { [ "security", "release: ce" ] }

      it { is_expected.to be_nil }
    end

    context "with no release label" do
      let(:labels) { [ "security" ] }

      it { is_expected.to include("Add one release label") }
    end

    context "with an unrecognized release label" do
      let(:labels) { [ "release: everything" ] }

      it { is_expected.to include("Add one release label") }
    end

    context "with two release labels" do
      let(:labels) { [ "release: ce", "release: skip" ] }

      it { is_expected.to include("Use only one release label (found release: ce, release: skip)") }
    end

    context "when listing the allowed labels" do
      let(:labels) { [] }

      it { is_expected.to include('"release: both", "release: income", "release: ce", "release: other", "release: skip"') }
    end
  end

  describe ".category_from_labels" do
    context "with release: both" do
      it { expect(described_class.category_from_labels([ "release: both" ])).to eq(:both) }
    end

    context "with release: income" do
      it { expect(described_class.category_from_labels([ "release: income" ])).to eq(:income) }
    end

    context "with release: ce" do
      it { expect(described_class.category_from_labels([ "release: ce" ])).to eq(:ce) }
    end

    context "with release: other" do
      it { expect(described_class.category_from_labels([ "dependencies", "release: other" ])).to eq(:other) }
    end

    context "with release: skip" do
      it { expect(described_class.category_from_labels([ "release: skip" ])).to eq(:skip) }
    end

    context "without a release label" do
      it { expect { described_class.category_from_labels([ "ruby" ]) }.to raise_error(ArgumentError, /Add one/) }
    end
  end

  describe ".pull_request_number" do
    context "with a PR reference" do
      it { expect(described_class.pull_request_number("Fix thing (#42) - Jane")).to eq("42") }
    end

    context "without a PR reference" do
      it { expect(described_class.pull_request_number("Fix thing - Jane")).to be_nil }
    end

    context "with a revert of a squashed PR" do
      it { expect(described_class.pull_request_number(%(Revert "Fix thing (#42)" (#99) - Jane))).to eq("99") }
    end
  end

  describe ReleaseNotes::Changes do
    let(:changes) { described_class.new }

    context "with dependabot bumps and other maintenance" do
      before do
        changes.add("Bump rack from 3.1.0 to 3.1.1 (#10) - dependabot[bot]", :other)
        changes.add("Fix CI cache (#11) - Jane", :other)
        changes.add("Bump the npm-minor group across 1 directory with 3 updates (#12) - dependabot[bot]", :other)
      end

      it "collapses the bumps into a leading summary line" do
        expect(changes.other).to eq([ "Bump rack, npm-minor", "Fix CI cache (#11) - Jane" ])
      end
    end

    context "with a bot commit that is not a version bump" do
      before { changes.add("fix: patch Dockerfile (#13) - github-actions[bot]", :other) }

      it "keeps it as its own line" do
        expect(changes.other).to eq([ "fix: patch Dockerfile (#13) - github-actions[bot]" ])
      end
    end

    context "with a skipped commit" do
      before { changes.add("Typo (#14) - Jane", :skip) }

      it "leaves it out of user facing changes" do
        expect(changes.user_facing).to be_empty
      end

      it "leaves it out of maintenance changes" do
        expect(changes.other).to be_empty
      end
    end

    context "with an unknown category" do
      it { expect { changes.add("x", :nope) }.to raise_error(ArgumentError) }
    end
  end

  describe ".changelog_entry" do
    let(:changes) { ReleaseNotes::Changes.new }

    before do
      changes.add("Add help modal (#20) - Jane", :ce)
      changes.add("Fix CI cache (#21) - Jane", :other)
    end

    it "starts with the release tier and fills empty user facing sections with a placeholder" do
      expect(described_class.changelog_entry("0.23.0", "major", changes)).to eq(<<~MARKDOWN)
        ## 0.23.0

        Release tier: MAJOR

        ### Emmy Income only user facing changes
        - No changes, nothing to review!

        ### Emmy CE only user facing changes
        - Add help modal [(#20)](https://github.com/CMS-Enterprise/emmy-app/pull/20) - Jane

        ### Other/Maintenance (Not user facing)
        - Fix CI cache [(#21)](https://github.com/CMS-Enterprise/emmy-app/pull/21) - Jane

      MARKDOWN
    end
  end

  describe ".slack_message" do
    let(:changes) { ReleaseNotes::Changes.new }
    let(:message) do
      described_class.slack_message(
        release_version: "0.23.0", changes: changes, production_version: "0.22.0", current_sha: "abcdef1234567890"
      )
    end

    context "with only Emmy CE changes" do
      before { changes.add("Add help modal (#20) - Jane", :ce) }

      it "tags the Emmy CE product lead" do
        expect(message.lines.first).to eq("🚀 Will deploy `0.23.0` to production: 🚀 (cc @emmy-platform @Jacob)\n")
      end

      it "links the full diff from the production version" do
        expect(message.lines.last).to eq(
          "See the full diff: https://github.com/CMS-Enterprise/emmy-app/compare/v0.22.0..abcdef1\n"
        )
      end
    end

    context "with Emmy CE and maintenance changes" do
      before do
        changes.add("Add help modal (#20) - Jane", :ce)
        changes.add("Fix CI cache (#21) - Jane", :other)
      end

      it "uses plain bullet characters and a blank line after each section so Slack pastes it without list spacing" do
        expect(message).to eq(<<~MESSAGE)
          🚀 Will deploy `0.23.0` to production: 🚀 (cc @emmy-platform @Jacob)
          🧪 *Open the launcher →* https://test.emmy.cms.gov/launcher

          📝 *Emmy Income only user facing changes*
          • No changes, nothing to review!

          🏆 *Emmy CE only user facing changes*
          • Add help modal [(#20)](https://github.com/CMS-Enterprise/emmy-app/pull/20) - Jane

          ⚙️ *Other/Maintenance (Not user facing)*
          • Fix CI cache [(#21)](https://github.com/CMS-Enterprise/emmy-app/pull/21) - Jane

          See the full diff: https://github.com/CMS-Enterprise/emmy-app/compare/v0.22.0..abcdef1
        MESSAGE
      end
    end

    context "with only Emmy Income changes" do
      before { changes.add("Fix paystub (#22) - Jane", :income) }

      it { expect(message.lines.first).to include("(cc @emmy-platform @Jake)") }
    end

    context "with changes to both products" do
      before { changes.add("Update header (#23) - Jane", :both) }

      it { expect(message).to include("👥 *User facing changes to Emmy Income + Emmy CE*\n• Update header") }
    end
  end

  describe ".update_release_files" do
    let(:root) { Dir.mktmpdir("release-notes-spec-") }

    before do
      FileUtils.mkdir_p(File.join(root, "app"))
      File.write(File.join(root, "app", "version.txt"), "0.22.0\n")
      File.write(File.join(root, "code.json"), %({\n  "name": "emmy",\n  "version": "0.22.0"\n}\n))
      File.write(File.join(root, "CHANGELOG.md"), "# Changelog\n\nIntro.\n\n## 0.22.0\n\nOld.\n")
      described_class.update_release_files(root, "0.23.0", "## 0.23.0\n\nNew.\n\n")
    end

    after { FileUtils.remove_entry(root) }

    it "inserts the entry above the newest release" do
      expect(File.read(File.join(root, "CHANGELOG.md"))).to eq(
        "# Changelog\n\nIntro.\n\n## 0.23.0\n\nNew.\n\n## 0.22.0\n\nOld.\n"
      )
    end

    it "updates code.json" do
      expect(JSON.parse(File.read(File.join(root, "code.json")))["version"]).to eq("0.23.0")
    end

    it "updates version.txt" do
      expect(described_class.current_version(root)).to eq("0.23.0")
    end
  end

  describe ".release_body" do
    let(:changelog_section) do
      described_class.extract_changelog_section(described_class.changelog_entry("0.23.0", "minor", changes), "0.23.0")
    end
    let(:changes) { ReleaseNotes::Changes.new }
    let(:body) { described_class.release_body(changelog_section, previous_tag: "v0.22.0", sha: "abcdef1234567890") }

    before do
      changes.add("Add help modal (#20) - Jane", :ce)
      changes.add("Fix CI cache (#21) - Jane", :other)
    end

    it "renders the changelog entry in the GitHub release format with a bold tier, emoji headings, and the full diff" do
      expect(body).to eq(<<~MARKDOWN)
        **MINOR**

        📝 *Emmy Income only user facing changes*
        - No changes, nothing to review!

        🏆 *Emmy CE only user facing changes*
        - Add help modal [(#20)](https://github.com/CMS-Enterprise/emmy-app/pull/20) - Jane

        ⚙️ *Other/Maintenance (Not user facing)*
        - Fix CI cache [(#21)](https://github.com/CMS-Enterprise/emmy-app/pull/21) - Jane

        See the full diff: https://github.com/CMS-Enterprise/emmy-app/compare/v0.22.0..abcdef1234567890
      MARKDOWN
    end

    context "with a heading added by hand in the release PR" do
      let(:changelog_section) { "Release tier: MAJOR\n\n### Breaking changes\n- Renamed a button\n" }

      it "keeps the heading as written" do
        expect(body).to start_with("**MAJOR**\n\n### Breaking changes\n- Renamed a button\n\nSee the full diff:")
      end
    end
  end

  describe ".extract_changelog_section" do
    let(:changelog) { "# Changelog\n\n## 0.23.0\n\nRelease tier: MINOR\n\n- New\n\n## 0.22.0\n\n- Old\n" }

    context "with a section followed by another release" do
      it "returns the body up to the next release" do
        expect(described_class.extract_changelog_section(changelog, "0.23.0")).to eq("Release tier: MINOR\n\n- New\n")
      end
    end

    context "with the last section" do
      it { expect(described_class.extract_changelog_section(changelog, "0.22.0")).to eq("- Old\n") }
    end

    context "with a version that is not in the changelog" do
      it { expect { described_class.extract_changelog_section(changelog, "0.2.0") }.to raise_error(ArgumentError) }
    end
  end
end
