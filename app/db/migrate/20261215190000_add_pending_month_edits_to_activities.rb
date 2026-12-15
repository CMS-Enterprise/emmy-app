class AddPendingMonthEditsToActivities < ActiveRecord::Migration[8.1]
  def change
    add_column :employment_activities, :pending_month_edit, :jsonb
    add_column :job_training_activities, :pending_month_edit, :jsonb
    add_column :volunteering_activities, :pending_month_edit, :jsonb
  end
end
