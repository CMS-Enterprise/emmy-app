# frozen_string_literal: true

module Personas
  # The Invitations API name trigger: an applicant named "<trigger> Persona"
  # gets that persona, in internal environments only. Any agency can use it.
  # Both names match case-insensitively, ignoring surrounding spaces.
  #
  # API only. The Launcher and tests attach personas explicitly.
  module ApiTrigger
    def self.persona_for(first_name:, last_name:)
      return nil unless Rails.application.config.is_internal_environment
      return nil unless last_name.to_s.strip.casecmp?(Persona::LAST_NAME)

      Catalog.find_by_trigger(first_name)
    end
  end
end
