require "rails_helper"

# Ties generated persona data to recorded Argyle responses.
#
# keys_read lists every key our Argyle parsers read (the from_argyle methods
# in app/services/aggregators/response_objects/, plus the address lookup in
# ArgyleReport). Every key must be present in every generated result and in
# at least one recorded fixture result. When Argyle's format drifts and a
# fixture is re-recorded, a key that disappears there fails this spec, which
# is the cue to update Personas::Renderers::Argyle to match.
#
# If you change a parser to read a new key, add it here.
RSpec.describe "Persona Argyle output contract" do # rubocop:disable RSpec/DescribeClass -- spans the renderer and recorded fixtures
  include ArgyleApiHelper

  keys_read = {
    "identities" => %w[
      account first_name last_name full_name birth_date email ssn phone_number
      address.postal_code employment employer hire_date termination_date
      employment_status employment_type base_pay.amount base_pay.period pay_cycle
    ],
    "account" => %w[source item],
    "paystubs" => %w[
      account gross_pay net_pay gross_pay_ytd paystub_period.start_date
      paystub_period.end_date paystub_date gross_pay_list hours deduction_list
      employment employer_address
    ],
    "gigs" => %w[
      account type status distance distance_unit duration start_datetime
      end_datetime earning_type income.pay
    ]
  }.freeze

  # Keys a parser reads that the generator emits but no recorded fixture has
  # yet. Gig.from_argyle reads "employment", and Argyle intends gigs to carry
  # it, but our recorded gigs predate that. Argyle's fix to send a matching
  # employment with gigs is expected in early January 2027. Once it ships,
  # re-record the gig fixtures, move "employment" into keys_read["gigs"] and
  # remove this exception.
  keys_generated_but_not_yet_recorded = {
    "gigs" => %w[employment]
  }.freeze

  # Recorded fixture file and the folders whose copy of it has results.
  def recorded_source(endpoint)
    {
      "identities" => [ "request_identity.json", %w[sarah bob kim] ],
      "account" => [ "request_account.json", %w[sarah bob kim] ],
      "paystubs" => [ "request_paystubs.json", %w[sarah bob kim] ],
      "gigs" => [ "request_gigs.json", %w[bob] ]
    }.fetch(endpoint)
  end

  let(:range) { Date.new(2026, 1, 1)..Date.new(2026, 6, 30) }

  def has_path?(hash, path)
    *parents, last = path.split(".")
    node = parents.reduce(hash) { |current, key| current.is_a?(Hash) ? current[key] : nil }
    node.is_a?(Hash) && node.key?(last)
  end

  def generated_results(endpoint)
    Personas::Catalog.all.flat_map do |persona|
      renderer = Personas::Renderers::Argyle.new(persona: persona, range: range)
      renderer.account_ids.flat_map do |account_id|
        response = renderer.public_send(endpoint, account: account_id)
        endpoint == "account" ? [ response ] : response["results"]
      end
    end
  end

  def recorded_results(endpoint)
    filename, folders = recorded_source(endpoint)
    folders.flat_map do |folder|
      response = argyle_load_relative_json_file(folder, filename)
      response.key?("results") ? response["results"] : [ response ]
    end
  end

  keys_read.each do |endpoint, paths|
    describe endpoint do
      it "emits every key the parsers read in every generated result" do
        results = generated_results(endpoint)
        expect(results).not_to be_empty

        missing = paths.reject { |path| results.all? { |result| has_path?(result, path) } }
        expect(missing).to be_empty, "generated #{endpoint} results are missing #{missing.join(', ')}"
      end

      it "reads only keys that the recorded fixtures also have" do
        results = recorded_results(endpoint)
        expect(results).not_to be_empty

        missing = paths.reject { |path| results.any? { |result| has_path?(result, path) } }
        expect(missing).to be_empty, "recorded #{endpoint} fixtures no longer have #{missing.join(', ')}"
      end
    end
  end

  keys_generated_but_not_yet_recorded.each do |endpoint, paths|
    describe "#{endpoint} keys not yet in the recorded fixtures" do
      it "are emitted in every generated result" do
        results = generated_results(endpoint)

        missing = paths.reject { |path| results.all? { |result| has_path?(result, path) } }
        expect(missing).to be_empty, "generated #{endpoint} results are missing #{missing.join(', ')}"
      end

      it "are still absent from the recorded fixtures" do
        present = paths.select { |path| recorded_results(endpoint).any? { |result| has_path?(result, path) } }
        expect(present).to be_empty, "recorded #{endpoint} fixtures now have #{present.join(', ')}; move them to keys_read and drop the exception"
      end
    end
  end
end
