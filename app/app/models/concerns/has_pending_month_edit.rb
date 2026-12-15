module HasPendingMonthEdit
  extend ActiveSupport::Concern

  def stage_month_edits?
    !draft? && requires_month_selection?
  end

  def month_edit_revision
    pending_month_edit&.fetch("revision", nil)
  end

  def editable_months
    return months_to_report unless pending_month_edit.present?

    pending_month_edit.fetch("months").map { |month| Date.iso8601(month) }
  end

  def editable_month_record(month)
    if pending_month_edit.blank?
      record = activity_months.find { |activity_month| activity_month.month == month }
      return record if record
    end

    # Build missing rows outside the association target so saving the activity cannot autosave them.
    records = activity_months.where(month: month)
    record = records.first || records.klass.new(records.scope_for_create)
    record.assign_attributes(month_value_fields.index_with { nil }) if record.new_record?
    values = pending_month_edit&.dig("values", month.iso8601)
    record.assign_attributes(values) if values
    record
  end

  def editable_month_records
    return activity_months.sort_by(&:month) unless pending_month_edit.present?

    editable_months.map { |month| editable_month_record(month) }
  end

  def select_months_for_edit!(months)
    return update_selected_months!(months) unless stage_month_edits?

    dates = months.map(&:iso8601)
    values = pending_month_edit&.fetch("values", {}) || {}
    store_month_edit!(dates, values.slice(*dates))
  end

  def save_month_for_edit!(record)
    return record.save! unless stage_month_edits?

    values = pending_month_edit&.fetch("values", {}) || {}
    values = values.merge(record.month.iso8601 => record.attributes.slice(*month_value_fields))
    store_month_edit!(editable_months.map(&:iso8601), values)
  end

  def incomplete_month_edit_index
    return unless pending_month_edit.present?

    editable_month_records.index { |record| !reportable_month?(record) }
  end

  def apply_month_edit!
    return unless pending_month_edit.present?

    months = editable_months
    values = pending_month_edit.fetch("values")
    update_selected_months!(months)
    values.each do |month, attributes|
      activity_months.find_or_initialize_by(month: Date.iso8601(month)).update!(attributes)
    end
    discard_month_edit!
  end

  def discard_month_edit!
    update!(pending_month_edit: nil) if pending_month_edit.present?
  end

  private

  def month_value_fields
    self.class.activity_months_class::FIELDS - %w[month]
  end

  def store_month_edit!(dates, values)
    update!(pending_month_edit: { revision: SecureRandom.uuid, months: dates, values: values })
  end
end
