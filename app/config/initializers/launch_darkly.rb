require 'ldclient-rb'

# In a real application, you would use an environment variable for the SDK key.
# For demonstration purposes, we use a placeholder or dummy key.
# We also want to avoid making real network requests in development/test by default.

LD_SDK_KEY = ENV.fetch('LAUNCHDARKLY_SDK_KEY', 'sdk-dummy-key')

module LaunchDarkly
  def self.client
    @client ||= LaunchDarkly::LDClient.new(LD_SDK_KEY, LaunchDarkly::Config.new(offline: Rails.env.test? || LD_SDK_KEY == 'sdk-dummy-key'))
  end
end

# Ensure the client is closed when the application shuts down
at_exit do
  LaunchDarkly.client.close
end
