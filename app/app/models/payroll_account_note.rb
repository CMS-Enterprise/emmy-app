class PayrollAccountNote < ApplicationRecord
  include Redactable

  belongs_to :payroll_account

  validates :notes, presence: true

  has_redactable_fields(
    notes: :string
  )

  def notes=(value)
    super(ActionController::Base.helpers.sanitize(value))
  end
end
