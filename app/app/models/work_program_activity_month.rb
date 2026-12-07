class WorkProgramActivityMonth < ApplicationRecord
  FIELDS = %w[month hours].freeze

  belongs_to :work_program_activity

  validates :month, presence: true
  validates :hours, numericality: { greater_than_or_equal_to: 0 }
end
