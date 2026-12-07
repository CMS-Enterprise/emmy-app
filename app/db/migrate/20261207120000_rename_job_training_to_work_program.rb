class RenameJobTrainingToWorkProgram < ActiveRecord::Migration[8.1]
  def change
    rename_table :job_training_activities, :work_program_activities
    rename_table :job_training_activity_months, :work_program_activity_months
    rename_column :work_program_activity_months, :job_training_activity_id, :work_program_activity_id

    reversible do |dir|
      dir.up do
        execute "UPDATE active_storage_attachments SET record_type = 'WorkProgramActivity' WHERE record_type = 'JobTrainingActivity'"
      end
      dir.down do
        execute "UPDATE active_storage_attachments SET record_type = 'JobTrainingActivity' WHERE record_type = 'WorkProgramActivity'"
      end
    end
  end
end
