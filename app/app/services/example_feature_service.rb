class ExampleFeatureService
  def self.call(user_id = 'anonymous')
    # LaunchDarkly uses a context (formerly user) object to evaluate flags.
    # We create a context with a unique key.
    context = { key: user_id }

    # variation(flag_key, context, default_value)
    # Using variation with a boolean flag for AB testing.
    # In LD, you can return strings, numbers, or JSON as well.
    if LaunchDarkly.client.variation("new-feature-flag", context, false)
      "Option A: The new feature is enabled via LaunchDarkly!"
    else
      "Option B: The old behavior remains."
    end
  end
end
