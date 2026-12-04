# Sends custom metrics to the Datadog Agent over DogStatsD.
#
# The Datadog Agent runs as a sidecar in the same ECS task as the app (see
# emmy-infra emmy/modules/ecs/datadog.tf), so it listens on localhost:8125. It
# is only deployed where DD_TRACE_ENABLED is "true"; everywhere else every
# method here is a no-op.
#
# The DogStatsD client adds the env, service and version tags from DD_ENV,
# DD_SERVICE and DD_VERSION.
#
# Tags must stay low-cardinality and must never contain applicant data: no
# flow IDs, account IDs, names or error messages.
module DatadogMetrics
  PREFIX = "emmy."

  module_function

  def enabled?
    ENV["DD_TRACE_ENABLED"] == "true"
  end

  def gauge(name, value, tags: {})
    send_metric(:gauge, name, value, tags)
  end

  def increment(name, tags: {})
    send_metric(:increment, name, nil, tags)
  end

  def distribution(name, value, tags: {})
    send_metric(:distribution, name, value, tags)
  end

  def send_metric(type, name, value, tags)
    return unless enabled?

    options = { tags: format_tags(tags) }
    if value.nil?
      client.public_send(type, "#{PREFIX}#{name}", options)
    else
      client.public_send(type, "#{PREFIX}#{name}", value, options)
    end
  rescue StandardError => e
    Rails.logger.warn("Unable to send Datadog metric #{name}: #{e.class}")
  end

  def format_tags(tags)
    tags.map { |key, value| "#{key}:#{value}" }
  end

  # Puma and Solid Queue fork worker processes. A DogStatsD client created
  # before a fork can't be shared with the child, so keep one client per
  # process.
  def client
    if @client.nil? || @client_pid != Process.pid
      require "datadog/statsd"
      @client_pid = Process.pid
      @client = Datadog::Statsd.new(
        ENV.fetch("DD_AGENT_HOST", "localhost"),
        ENV.fetch("DD_DOGSTATSD_PORT", 8125).to_i
      )
    end
    @client
  end

  def reset!
    @client&.close
    @client = nil
    @client_pid = nil
  end
end
