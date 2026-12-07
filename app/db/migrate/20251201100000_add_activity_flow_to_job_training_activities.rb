class AddActivityFlowToJobTrainingActivities < ActiveRecord::Migration[7.2]
  def change
    up_only { execute "DELETE FROM job_training_activities" }
    add_reference :job_training_activities, :activity_flow, null: false, foreign_key: true
  end
end
