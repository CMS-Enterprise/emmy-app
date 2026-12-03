class EnrollmentTermTableComponent < ViewComponent::Base
  renders_one :enrollment_status
  renders_one :term_details

  def initialize(nsc_enrollment_term:, education_activity: nil, class_names: "", show_enrollment_status: true, review: false, enrollment_terms: nil)
    @enrollment_terms = enrollment_terms || [ nsc_enrollment_term ]
    @review = review
    @education_activity = education_activity
    @nsc_enrollment_term = nsc_enrollment_term
    @class_names = class_names
    @show_enrollment_status = show_enrollment_status
  end

  def enrollment_status_label
    if @enrollment_terms.many?
      I18n.t("components.enrollment_term_table_component.enrollment_status")
    else
      I18n.t("components.enrollment_term_table_component.most_recent_enrollment_status")
    end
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
