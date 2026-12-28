class PayrollAccountNote < ApplicationRecord
  belongs_to :payroll_account

  validates :notes, presence: true

  def notes=(value)
    super(ActionController::Base.helpers.sanitize(value))
  end
end
