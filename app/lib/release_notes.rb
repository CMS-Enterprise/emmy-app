# frozen_string_literal: true

module ReleaseNotes
  NO_CHANGES_PLACEHOLDER = "- No changes, nothing to review!"
  REPOSITORY_URL = "https://github.com/CMS-Enterprise/emmy-app"
  SEMANTIC_VERSION = /\A(\d+)\.(\d+)\.(\d+)\z/
  RELEASE_LABELS = {
    "release: both" => :both,
    "release: income" => :income,
    "release: ce" => :ce,
    "release: other" => :other,
    "release: skip" => :skip
  }.freeze

  class Changes
    attr_reader :both, :income, :ce

    def initialize
      @both = []
      @income = []
      @ce = []
      @other = []
      @dependabot_bumps = []
    end

    def add(commit, category)
      case category
      when :both then both << commit
      when :income then income << commit
      when :ce then ce << commit
      when :other then add_other(commit)
      when :skip then nil
      else raise ArgumentError, "Unknown category: #{category.inspect}"
      end
    end

    def other
      return @other if @dependabot_bumps.empty?

      [ "Bump #{@dependabot_bumps.join(', ')}" ] + @other
    end

    def user_facing
      both + income + ce
    end

    private

    def add_other(commit)
      bump = commit.end_with?("[bot]") && commit.match(/^Bump (?:the )?(\S+) (?:from|group) /)
      bump ? @dependabot_bumps << bump[1] : @other << commit
    end
  end

  module_function

  def linkify_jira(text)
    linked_text = text.gsub(/\(#(\d+)\)/) do
      "[(##{$1})](#{REPOSITORY_URL}/pull/#{$1})"
    end

    linked_text.gsub(/^\[?(?:FFS-)?(\d{3,4})(-[0-9]+)?\]?:?\s+(.*)$/) do
      "#{Regexp.last_match(3)} [[FFS-#{Regexp.last_match(1)}]](https://jiraent.cms.gov/browse/FFS-#{Regexp.last_match(1)})"
    end
  end

  def parse_version(version)
    match = version.match(SEMANTIC_VERSION)
    raise ArgumentError, "Invalid semantic version: #{version}" unless match

    match.captures.map(&:to_i)
  end

  def next_version(current_version, bump)
    major, minor, patch = parse_version(current_version)

    case bump
    when "major" then "#{major + 1}.0.0"
    when "minor" then "#{major}.#{minor + 1}.0"
    when "patch" then "#{major}.#{minor}.#{patch + 1}"
    else raise ArgumentError, "Invalid version bump: #{bump}"
    end
  end

  def default_version_bump(current_version, user_facing_changes)
    if user_facing_changes.any? && !current_version.start_with?("0.")
      "major"
    else
      "minor"
    end
  end

  def release_label_error(labels)
    release_labels = labels.select { |label| RELEASE_LABELS.key?(label) }
    return if release_labels.one?

    allowed = RELEASE_LABELS.keys.map { |label| "\"#{label}\"" }.join(", ")
    if release_labels.empty?
      "Add one release label. Allowed labels: #{allowed}"
    else
      "Use only one release label (found #{release_labels.join(', ')}). Allowed labels: #{allowed}"
    end
  end

  def category_from_labels(labels)
    error = release_label_error(labels)
    raise ArgumentError, error if error

    RELEASE_LABELS.fetch(labels.find { |label| RELEASE_LABELS.key?(label) })
  end

  def pull_request_number(commit)
    commit[/\(#(\d+)\)/, 1]
  end

  def append_changes(output, heading, changes, empty_message: nil)
    return output if changes.empty? && empty_message.nil?

    output << "#{heading}\n"
    if changes.empty?
      output << "#{empty_message}\n"
    else
      changes.each { |change| output << "- #{linkify_jira(change)}\n" }
    end
    output
  end

  def append_changelog_section(output, heading, changes, empty_message: nil)
    original_length = output.length
    append_changes(output, "### #{heading}", changes, empty_message: empty_message)
    output << "\n" if output.length > original_length
  end

  def changelog_entry(version, bump, changes)
    entry = +"## #{version}\n\nVersion bump: #{bump.upcase}\n\n"
    append_changelog_section(entry, "User facing changes to Emmy Income + Emmy CE", changes.both)
    append_changelog_section(
      entry, "Emmy Income only user facing changes", changes.income, empty_message: NO_CHANGES_PLACEHOLDER
    )
    append_changelog_section(
      entry, "Emmy CE only user facing changes", changes.ce, empty_message: NO_CHANGES_PLACEHOLDER
    )
    append_changelog_section(entry, "Other/Maintenance (Not user facing)", changes.other)
    entry
  end

  def tags_for_changes(changes)
    has_income = (changes.both + changes.income).any?
    has_ce = (changes.both + changes.ce).any?

    if has_income && !has_ce
      "@emmy-platform @Jake"
    elsif has_ce && !has_income
      "@emmy-platform @Jacob"
    else
      "@emmy-platform @Jake @Jacob"
    end
  end

  def slack_message(release_version:, changes:, production_version:, current_sha:)
    output = +"🚀 Will deploy `#{release_version}` to production: 🚀 (cc #{tags_for_changes(changes)})\n"
    output << "🧪 *Open the launcher →* https://test.emmy.cms.gov/launcher\n\n"
    append_changes(output, "👥 *User facing changes to Emmy Income + Emmy CE*", changes.both)
    append_changes(
      output, "📝 *Emmy Income only user facing changes*", changes.income, empty_message: NO_CHANGES_PLACEHOLDER
    )
    append_changes(
      output, "🏆 *Emmy CE only user facing changes*", changes.ce, empty_message: NO_CHANGES_PLACEHOLDER
    )
    append_changes(output, "⚙️ *Other/Maintenance (Not user facing)*", changes.other)
    output << "\n"
    output << "See the full diff: #{REPOSITORY_URL}/compare/v#{production_version}..#{current_sha[0, 7]}\n"
  end

  def version_path(root)
    File.join(root, "app", "version.txt")
  end

  def current_version(root)
    version = File.read(version_path(root)).strip
    parse_version(version)
    version
  end

  def update_release_files(root, version, entry)
    changelog_path = File.join(root, "CHANGELOG.md")
    code_json_path = File.join(root, "code.json")

    changelog = File.read(changelog_path)
    first_release_heading = changelog.index(/^## /)
    raise "Could not find a release heading in CHANGELOG.md" unless first_release_heading

    code_json = File.read(code_json_path)
    updated_code_json = code_json.sub(/("version"\s*:\s*)"[^"]*"/) { "#{Regexp.last_match(1)}\"#{version}\"" }
    raise "Could not find version in code.json" if updated_code_json == code_json

    File.write(changelog_path, changelog.insert(first_release_heading, entry))
    File.write(code_json_path, updated_code_json)
    File.write(version_path(root), "#{version}\n")
  end

  def extract_changelog_section(changelog, version)
    lines = changelog.lines
    start = lines.index { |line| line.chomp == "## #{version}" }
    raise ArgumentError, "Could not find ## #{version} in CHANGELOG.md" unless start

    finish = lines[(start + 1)..].index { |line| line.start_with?("## ") }
    body = finish ? lines[(start + 1)...(start + 1 + finish)] : lines[(start + 1)..]
    "#{body.join.strip}\n"
  end
end
