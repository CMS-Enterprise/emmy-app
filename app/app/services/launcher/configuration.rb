class Launcher::Configuration
  def self.data
    @data ||= Rails.application.config_for(:launcher).to_h.deep_stringify_keys
  end

  def self.agencies
    data.fetch("agencies").slice(*Rails.application.config.client_agencies.client_agency_ids)
  end

  def self.invitation_type(agency_id, type)
    preset = data.fetch("invitation_types").fetch(type)
    fields = agencies.fetch(agency_id).fetch(type) { preset.fetch("metadata_fields") }
    preset.merge("metadata_fields" => fields)
  end

  def self.personas
    data.fetch("personas").merge(
      Launcher::FakeNscScenarios::USER_PROFILES.to_h do |profile|
        [ profile.scenario_key, {
          "first_name" => profile.first_name,
          "last_name" => profile.last_name,
          "date_of_birth" => profile.date_of_birth.iso8601
        } ]
      end
    )
  end

  def self.metadata_fields
    agencies.keys.index_with do |agency_id|
      data.fetch("invitation_types").keys.index_with do |type|
        invitation_type(agency_id, type).fetch("metadata_fields")
      end
    end
  end
end
