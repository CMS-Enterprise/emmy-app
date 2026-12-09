class WorkProgramActivityMonth < ApplicationRecord
  self.table_name = "job_training_activity_months"

  FIELDS = %w[month hours].freeze

  belongs_to :work_program_activity, foreign_key: :job_training_activity_id, inverse_of: :work_program_activity_months
  alias_attribute :work_program_activity_id, :job_training_activity_id

  validates :month, presence: true
  validates :hours, numericality: { greater_than_or_equal_to: 0 }
end
