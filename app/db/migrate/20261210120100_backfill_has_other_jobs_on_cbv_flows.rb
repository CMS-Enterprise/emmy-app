class BackfillHasOtherJobsOnCbvFlows < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    # has_other_jobs is only ever set by Cbv::OtherJobsController, and only to
    # true/false (see other_jobs_params). Flows that skipped or never reached
    # that page (e.g. by navigating straight to summary/submit) are left with
    # a null value, which fails strict boolean JSON schema validation on
    # transmission (see e.g. LA's income_report schema).
    CbvFlow.where(has_other_jobs: nil).in_batches.update_all(has_other_jobs: false)
  end

  def down
    # Null values can't be distinguished from legitimate `false` answers once
    # backfilled, so there's nothing meaningful to revert here.
  end
end
