# frozen_string_literal: true

module Personas
  # Lets testers attach a persona through the existing Invitations API, without
  # changing its contract, by naming the applicant "<trigger> Persona".
  # API only: the Launcher and specs attach personas explicitly.
  module ApiTrigger
    def self.persona_for(first_name:, last_name:)
      return nil unless Rails.application.config.is_internal_environment
      return nil unless last_name.to_s.strip.casecmp?(Persona::LAST_NAME)

      Catalog.find_by_trigger(first_name)
    end
  end
end
