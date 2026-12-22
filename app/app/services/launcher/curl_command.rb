class Launcher::CurlCommand
  def self.build(url:, payload:)
    [
      "curl --request POST #{quote(url)}",
      '--header "Authorization: Bearer $EMMY_TOKEN"',
      "--header 'Content-Type: application/json'",
      "--data-raw #{quote(JSON.pretty_generate(payload))}"
    ].join(" \\\n  ")
  end

  def self.quote(value)
    "'#{value.gsub("'") { %q('"'"') }}'"
  end
  private_class_method :quote
end
