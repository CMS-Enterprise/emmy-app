# frozen_string_literal: true

module Personas
  # A test persona: who they are, what jobs they hold, and what Emmy should
  # conclude about them. expected_outcomes is keyed by flow type
  # (e.g. { activity: :meets }) so an Income outcome can sit beside it later.
  Persona = Data.define(
    :key,
    :trigger_first_name,
    :la_scenario,
    :employers,
    :education,
    :expected_outcomes
  ) do
    def initialize(education: nil, **attributes)
      super
    end

    # Every persona shares this last name; the API trigger requires it.
    def last_name
      "Persona"
    end

    def summary
      employers.map(&:summary).join(" + ")
    end
  end
end
