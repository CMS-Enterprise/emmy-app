class AddSelectedMonthsToWorkProgramAndCommunityService < ActiveRecord::Migration[8.1]
  def change
    add_column :job_training_activities, :selected_months, :date, array: true
    add_column :volunteering_activities, :selected_months, :date, array: true
  end
end
