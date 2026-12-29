module PersonaHelper
  JSON_HEADERS = { "Content-Type" => "application/json" }.freeze

  # Answers Argyle's HTTP API with a test persona's generated data, so a real
  # Aggregators::Sdk::ArgyleService and ArgyleReport run unchanged. Paystubs
  # and gigs are rendered for the dates each request asks for. Returns the
  # persona's Argyle account IDs, one per employer, for the spec's payroll
  # accounts.
  #
  # A flow whose invitation has a persona (the activity_flow_invitation
  # factory's :with_test_persona trait) needs no stubbing: ArgyleServiceResolver
  # already answers from the persona. Use this for code that builds its own
  # ArgyleService.
  #
  #   account_ids = stub_persona(:w2_weekly)
  #   create(:payroll_account, :argyle_fully_synced, flow: flow, aggregator_account_id: account_ids.first)
  def stub_persona(key)
    persona = Personas::Catalog.find(key) || raise(KeyError, "no test persona #{key.inspect}")
    service = Personas::ArgyleService.new(persona: persona, real_service: nil)
    account_ids = Personas::Renderers::Argyle.new(persona: persona, range: Date.current..Date.current).account_ids

    account_ids.each do |account_id|
      stub_persona_request(%r{/v2/identities}, account_id) { service.fetch_identities_api(account: account_id) }
      stub_request(:get, %r{/v2/accounts/#{account_id}\z})
        .to_return(status: 200, body: service.fetch_account_api(account: account_id).to_json, headers: JSON_HEADERS)
      stub_persona_request(%r{/v2/paystubs}, account_id) do |query|
        service.fetch_paystubs_api(account: account_id, from_start_date: query["from_start_date"], to_start_date: query["to_start_date"])
      end
      stub_persona_request(%r{/v2/gigs}, account_id) do |query|
        service.fetch_gigs_api(account: account_id, from_start_datetime: query["from_start_datetime"], to_start_datetime: query["to_start_datetime"])
      end
    end

    account_ids
  end

  private

  def stub_persona_request(path, account_id)
    stub_request(:get, path).with(query: hash_including("account" => account_id)).to_return do |request|
      { status: 200, body: yield(request.uri.query_values).to_json, headers: JSON_HEADERS }
    end
  end
end
