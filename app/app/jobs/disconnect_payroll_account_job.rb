# Tears down a payroll account's remote aggregator connection (e.g. deletes
# the account from Argyle). This performs a real network call with its own
# timeouts, so it must never run while holding a database lock or
# transaction: callers should enqueue it only after committing, not
# call PayrollAccount#safely_delete_aggregator_account directly from inside one.
class DisconnectPayrollAccountJob < ApplicationJob
  self.enqueue_after_transaction_commit = true
  queue_as :default

  def perform(payroll_account_id)
    PayrollAccount.find(payroll_account_id).safely_delete_aggregator_account
  end
end
