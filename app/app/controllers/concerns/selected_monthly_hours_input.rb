module SelectedMonthlyHoursInput
  extend ActiveSupport::Concern

  include MonthlyHoursInput

  included do
    helper_method :month_selection_path
  end

  private

  def ensure_months_selected
    redirect_to month_selection_path if hours_input_months.empty?
  end

  def hours_input_months
    hours_input_activity.editable_months
  end

  def valid_hours_submission?
    return super unless hours_input_activity.uses_selected_month_hours?

    hours_input_activity.reportable_month?(@activity_month)
  end

  def add_hours_submission_errors
    return super unless hours_input_activity.uses_selected_month_hours?

    @activity_month.errors.add(:hours, I18n.t("activities.selected_month_hours.field_error"))
  end
end
