# frozen_string_literal: true

module ReleaseNotes
  NO_CHANGES_PLACEHOLDER = "No changes, nothing to review!"
  REPOSITORY_URL = "https://github.com/CMS-Enterprise/emmy-app"
  SEMANTIC_VERSION = /\A(\d+)\.(\d+)\.(\d+)\z/
  RELEASE_LABELS = {
    "release: both" => :both,
    "release: income" => :income,
    "release: ce" => :ce,
    "release: other" => :other,
    "release: skip" => :skip
  }.freeze
  SECTIONS = [
    { category: :both, title: "User facing changes to Emmy Income + Emmy CE", emoji: "👥", placeholder: false },
    { category: :income, title: "Emmy Income only user facing changes", emoji: "📝", placeholder: true },
    { category: :ce, title: "Emmy CE only user facing changes", emoji: "🏆", placeholder: true },
    { category: :other, title: "Other/Maintenance (Not user facing)", emoji: "⚙️", placeholder: false }
  ].freeze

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

  def next_version(current_version, tier)
    major, minor, patch = parse_version(current_version)

    case tier
    when "major" then "#{major}.#{minor + 1}.0"
    when "minor", "patch" then "#{major}.#{minor}.#{patch + 1}"
    else raise ArgumentError, "Invalid release tier: #{tier}"
    end
  end

  def default_tier(user_facing_changes)
    user_facing_changes.any? ? "major" : "minor"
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
    commit.scan(/\(#(\d+)\)/).last&.first
  end

  def append_changes(output, heading, changes, bullet:, placeholder: false)
    return output if changes.empty? && !placeholder

    output << "#{heading}\n"
    lines = changes.empty? ? [ NO_CHANGES_PLACEHOLDER ] : changes.map { |change| linkify_jira(change) }
    lines.each { |line| output << "#{bullet} #{line}\n" }
    output
  end

  def append_section(output, heading, changes, bullet:, placeholder: false)
    original_length = output.length
    append_changes(output, heading, changes, bullet: bullet, placeholder: placeholder)
    output << "\n" if output.length > original_length
  end

  def emoji_heading(section)
    "#{section[:emoji]} *#{section[:title]}*"
  end

  def append_sections(output, changes, bullet:)
    SECTIONS.each do |section|
      heading = yield(section)
      append_section(
        output, heading, changes.public_send(section[:category]), bullet: bullet, placeholder: section[:placeholder]
      )
    end
    output
  end

  def changelog_entry(version, tier, changes)
    entry = +"## #{version}\n\nRelease tier: #{tier.upcase}\n\n"
    append_sections(entry, changes, bullet: "-") { |section| "### #{section[:title]}" }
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
    append_sections(output, changes, bullet: "•") { |section| emoji_heading(section) }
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

  def release_body(changelog_section, previous_tag:, sha:)
    headings = SECTIONS.to_h { |section| [ "### #{section[:title]}", emoji_heading(section) ] }
    body = changelog_section.lines.map do |line|
      stripped = line.chomp
      if (tier = stripped[/\ARelease tier: (\w+)\z/, 1])
        "**#{tier}**\n"
      else
        headings.key?(stripped) ? "#{headings[stripped]}\n" : line
      end
    end
    "#{body.join.rstrip}\n\nSee the full diff: #{REPOSITORY_URL}/compare/#{previous_tag}..#{sha}\n"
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
