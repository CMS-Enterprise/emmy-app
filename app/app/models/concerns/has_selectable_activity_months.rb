module HasSelectableActivityMonths
  extend ActiveSupport::Concern

  def requires_month_selection?
    uses_selected_month_hours? &&
      !(activity_flow.reporting_window_type == "application" && activity_flow.reporting_window_months == 1)
  end

  def uses_selected_month_hours?
    # Existing activities have no selection and keep their original hours entry flow.
    activity_flow.tokenized? && !selected_months.nil?
  end

  def months_to_report
    return selected_months.sort if requires_month_selection?

    activity_flow.reporting_months.map(&:beginning_of_month)
  end

  def first_unreported_month_index
    reported_months = activity_months.pluck(:month)
    months_to_report.index { |month| reported_months.exclude?(month) }
  end

  def reportable_month?(record)
    record.hours&.positive?
  end

  def update_selected_months!(months)
    transaction do
      update!(selected_months: months)
      activity_months.where.not(month: months).destroy_all
    end
  end
end
