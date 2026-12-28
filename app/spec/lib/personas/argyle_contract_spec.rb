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

  # Keys a parser reads that no recorded fixture has. The generator leaves
  # them out too, so persona data looks like what Argyle actually sends.
  # Gig.from_argyle reads "employment", but recorded gigs never carry it.
  keys_read_but_never_recorded = {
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

  keys_read_but_never_recorded.each do |endpoint, paths|
    describe "#{endpoint} keys Argyle does not send" do
      it "are still absent from the recorded fixtures" do
        present = paths.select { |path| recorded_results(endpoint).any? { |result| has_path?(result, path) } }
        expect(present).to be_empty, "recorded #{endpoint} fixtures now have #{present.join(', ')}; move them to keys_read"
      end

      it "are left out of the generated results" do
        present = paths.select { |path| generated_results(endpoint).any? { |result| has_path?(result, path) } }
        expect(present).to be_empty, "generated #{endpoint} results have #{present.join(', ')}, which Argyle does not send"
      end
    end
  end
end
