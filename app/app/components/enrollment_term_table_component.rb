class EnrollmentTermTableComponent < ViewComponent::Base
  renders_one :enrollment_status
  renders_one :term_details

  def initialize(nsc_enrollment_term:, education_activity: nil, class_names: "", show_enrollment_status: true, review: false, enrollment_terms: nil, enrollment_status_label: nil)
    @enrollment_terms = enrollment_terms || [ nsc_enrollment_term ]
    @enrollment_status_label = enrollment_status_label
    @review = review
    @education_activity = education_activity
    @nsc_enrollment_term = nsc_enrollment_term
    @class_names = class_names
    @show_enrollment_status = show_enrollment_status
  end

  def enrollment_status_text(enrollment_status)
    case enrollment_status.to_sym
    when :full_time
      I18n.t("components.enrollment_term_table_component.status.full_time")
    when :three_quarter_time
      I18n.t("components.enrollment_term_table_component.status.three_quarter_time")
    when :half_time
      I18n.t("components.enrollment_term_table_component.status.half_time")
    when :less_than_half_time
      I18n.t("components.enrollment_term_table_component.status.less_than_half_time")
    when :leave_of_absence, :withdrawn, :graduated, :deceased
      I18n.t("components.enrollment_term_table_component.status.#{enrollment_status}")
    when :enrolled
      I18n.t("components.enrollment_term_table_component.status.enrolled")
    when :unknown
      I18n.t("shared.not_applicable")
    end
  end
end
