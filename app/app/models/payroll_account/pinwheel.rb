class PayrollAccount::Pinwheel < PayrollAccount
  JOBS_TO_WEBHOOK_EVENTS = {
    # Mapping of job name (in supported jobs) to the webhook event name that
    # signifies its completion.
    "paystubs" => "paystubs.fully_synced",
    "employment" => "employment.added",
    "income" => "income.added",
    "identity" => "identity.added",
    "shifts" => "shifts.added"
  }

  include Redactable
  has_redactable_fields(
    additional_information: :string
  )

  def has_received_all_webhooks?
    (supported_jobs.exclude?("paystubs") || find_webhook_event(JOBS_TO_WEBHOOK_EVENTS["paystubs"]).present?) &&
      (supported_jobs.exclude?("shifts") || find_webhook_event(JOBS_TO_WEBHOOK_EVENTS["shifts"]).present?) &&
      (supported_jobs.exclude?("employment") || find_webhook_event(JOBS_TO_WEBHOOK_EVENTS["employment"]).present?) &&
      (supported_jobs.exclude?("income") || find_webhook_event(JOBS_TO_WEBHOOK_EVENTS["income"]).present?) &&
      (supported_jobs.exclude?("identity") || find_webhook_event(JOBS_TO_WEBHOOK_EVENTS["identity"]).present?)
  end

  def has_fully_synced?
    has_received_all_webhooks?
  end

  def job_succeeded?(job)
    job_status(job) == :succeeded
  end

  def job_status(job)
    if supported_jobs.exclude?(job)
      :unsupported
    elsif find_webhook_event(JOBS_TO_WEBHOOK_EVENTS[job], :success).present?
      :succeeded
    elsif find_webhook_event(JOBS_TO_WEBHOOK_EVENTS[job], :error).present?
      :failed
    else
      :in_progress
    end
  end

  def necessary_jobs_succeeded?
    job_succeeded?("paystubs") || (job_succeeded?("employment") && job_succeeded?("identity"))
  end

  def redact!
    super
    update_column(:additional_information, Redactable::REDACTION_REPLACEMENTS[:string])
    payroll_account_notes.find_each(&:redact!)
    touch(:redacted_at)
  rescue => ex
    raise ex unless Rails.env.production?

    NewRelic::Agent.notice_error(ex)
    Rails.logger.error "Unable to redact PayrollAccount::Pinwheel Account ID #{aggregator_account_id} - #{ex.message}"
    GenericEventTracker.new.track("DataRedactionFailure", nil, { account_id: aggregator_account_id })
  end
end
