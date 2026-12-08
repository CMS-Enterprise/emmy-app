class WorkProgramActivity < Activity
  # Web and worker releases share this table during rolling deployments.
  self.table_name = "job_training_activities"

  include Redactable

  has_redactable_fields(
    program_name: :string,
    organization_name: :string,
    organization_address: :string,
    contact_name: :string,
    contact_email: :email,
    contact_phone_number: :string,
    street_address: :string,
    street_address_line_2: :string,
    city: :string,
    state: :string,
    zip_code: :string,
    additional_comments: :string
  )

  include HasActivityMonths
  include HasSelectableActivityMonths
  include DocumentUploadable

  FIELDS = %w[
    program_name
    organization_name
    organization_address
    street_address
    street_address_line_2
    city
    state
    zip_code
    contact_name
    contact_email
    contact_phone_number
  ].freeze

  validates :organization_name, :program_name, presence: true

  has_many :work_program_activity_months, foreign_key: :job_training_activity_id, inverse_of: :work_program_activity, dependent: :destroy
  has_activity_months :work_program_activity_months

  # Both releases must be able to find uploads created by the other.
  def self.polymorphic_name
    "JobTrainingActivity"
  end

  def self.activity_type
    :work_programs
  end

  def formatted_address
    locality = [ city, state ].compact_blank.join(", ")
    locality_zip = [ locality, zip_code ].compact_blank.join(" ")
    [ street_address, street_address_line_2, locality_zip ].compact_blank.join(", ").presence || organization_address.presence
  end

  def document_upload_object_title
    program_name
  end

  def document_upload_months_to_verify
    work_program_activity_months.map(&:month)
  end

  def document_upload_details_for_month(month)
    month_record = work_program_activity_months
      .find { |activity_month| activity_month.month == month }

    I18n.t("shared.hours", count: ApplicationHelper.format_decimal_amount(month_record.hours)) if month_record
  end

  def document_upload_suggestion_text
    "activities.work_programs.document_upload_suggestion_text_html"
  end

  def document_upload_header_title_i18n_key
    "activities.work_programs.title_singular"
  end
end
