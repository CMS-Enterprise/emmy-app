class Launcher::InvitationClient
  def self.create(agency_id:, endpoint:, payload:, origin:)
    user = User.find_or_create_by!(email: "launcher+#{agency_id}@navapbc.com", client_agency_id: agency_id) do |account|
      account.is_service_account = true
    end
    token = user.api_access_tokens.where(deleted_at: nil).first || user.api_access_tokens.create!
    json = payload.to_json
    uri = URI.parse(origin)

    # Dispatch through the real API routes and authentication in-process. This
    # keeps credentials server-side and works with single-worker dev servers.
    status, _headers, body = Rails.application.call(
      "REQUEST_METHOD" => "POST",
      "SCRIPT_NAME" => "",
      "PATH_INFO" => endpoint,
      "QUERY_STRING" => "",
      "SERVER_NAME" => uri.host,
      "SERVER_PORT" => uri.port.to_s,
      "HTTP_HOST" => "#{uri.host}:#{uri.port}",
      "rack.url_scheme" => uri.scheme,
      "rack.input" => StringIO.new(json),
      "CONTENT_TYPE" => "application/json",
      "CONTENT_LENGTH" => json.bytesize.to_s,
      "HTTP_ACCEPT" => "application/json",
      "HTTP_AUTHORIZATION" => "Bearer #{token.access_token}"
    )
    response = +""
    body.each { |part| response << part }
    parsed = begin
      JSON.parse(response)
    rescue JSON::ParserError
      { "error" => response.truncate(500) }
    end
    [ status, parsed ]
  ensure
    body&.close if body.respond_to?(:close)
  end
end
