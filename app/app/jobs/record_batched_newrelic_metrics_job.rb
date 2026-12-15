class RecordBatchedNewrelicMetricsJob < ApplicationJob
  queue_as :default

  def perform
    counts = {
      "PendingJobs" => SolidQueue::ReadyExecution.count,
      "FailedJobs" => SolidQueue::FailedExecution.count,
      "ClaimedJobs" => SolidQueue::ClaimedExecution.count
    }

    counts.each do |name, count|
      NewRelic::Agent.record_metric("Custom/SolidQueue/#{name}", count)
      DatadogMetrics.gauge("solid_queue.#{name.underscore}", count)
    end
  end
end
