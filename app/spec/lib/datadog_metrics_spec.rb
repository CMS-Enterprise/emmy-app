require "rails_helper"
require "datadog/statsd"

RSpec.describe DatadogMetrics do
  let(:statsd) { instance_double(Datadog::Statsd, gauge: nil, increment: nil, distribution: nil, close: nil) }

  before do
    described_class.reset!
    allow(Datadog::Statsd).to receive(:new).and_return(statsd)
  end

  after { described_class.reset! }

  context "when DD_TRACE_ENABLED is not true" do
    around { |ex| ClimateControl.modify(DD_TRACE_ENABLED: nil) { ex.run } }

    it "does not create a client or send anything" do
      described_class.gauge("solid_queue.pending_jobs", 3)
      described_class.increment("job.failed")

      expect(Datadog::Statsd).not_to have_received(:new)
    end
  end

  context "when DD_TRACE_ENABLED is true" do
    around { |ex| ClimateControl.modify(DD_TRACE_ENABLED: "true") { ex.run } }

    it "sends a prefixed gauge with formatted tags" do
      described_class.gauge("solid_queue.pending_jobs", 3, tags: { queue: "default" })

      expect(statsd).to have_received(:gauge)
        .with("emmy.solid_queue.pending_jobs", 3, { tags: [ "queue:default" ] })
    end

    it "sends a prefixed increment" do
      described_class.increment("job.failed", tags: { job_class: "TestJob", final_attempt: false })

      expect(statsd).to have_received(:increment)
        .with("emmy.job.failed", { tags: [ "job_class:TestJob", "final_attempt:false" ] })
    end

    it "sends a prefixed distribution" do
      described_class.distribution("sync.wait_time_seconds", 4.5)

      expect(statsd).to have_received(:distribution)
        .with("emmy.sync.wait_time_seconds", 4.5, { tags: [] })
    end

    it "connects to the agent sidecar on localhost by default" do
      described_class.increment("job.failed")

      expect(Datadog::Statsd).to have_received(:new).with("localhost", 8125)
    end

    it "reuses one client within a process" do
      described_class.increment("job.failed")
      described_class.increment("job.failed")

      expect(Datadog::Statsd).to have_received(:new).once
    end

    it "creates a new client after a fork" do
      described_class.increment("job.failed")
      allow(Process).to receive(:pid).and_return(Process.pid + 1)
      described_class.increment("job.failed")

      expect(Datadog::Statsd).to have_received(:new).twice
    end

    it "logs instead of raising when sending fails" do
      allow(statsd).to receive(:increment).and_raise(SocketError)
      allow(Rails.logger).to receive(:warn)

      expect { described_class.increment("job.failed") }.not_to raise_error
      expect(Rails.logger).to have_received(:warn).with(/job\.failed/)
    end
  end
end
