class AddDefaultToHasOtherJobsOnCbvFlows < ActiveRecord::Migration[8.1]
  def change
    change_column_default :cbv_flows, :has_other_jobs, from: nil, to: false
  end
end
