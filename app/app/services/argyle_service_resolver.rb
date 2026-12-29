# The one place that builds an Argyle service for a flow. A flow with a test
# persona gets a Personas::ArgyleService, which answers Argyle data from the
# persona; every other flow gets the real Argyle service for its agency.
class ArgyleServiceResolver
  def self.for(flow, agency_config: Rails.application.config.client_agencies)
    environment = agency_config[flow.cbv_applicant.client_agency_id].argyle_environment
    real_service = Aggregators::Sdk::ArgyleService.new(environment)

    persona = flow.test_persona
    return real_service unless persona

    Personas::ArgyleService.new(persona: persona, real_service: real_service)
  end
end
