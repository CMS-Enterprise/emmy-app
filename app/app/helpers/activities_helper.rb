module ActivitiesHelper
  def activity_reporting_name(flow)
    return unless flow.is_a?(ActivityFlow) && flow.activity_flow_invitation.present?

    applicant = flow.cbv_applicant
    return unless applicant.first_name.present? && applicant.last_name.present?

    [ applicant.first_name.strip, applicant.last_name.strip ].join(" ")
  end

  def document_upload_page_title(activity)
    unless activity.activity_flow.tokenized?
      return t(activity.document_upload_title_i18n_key, name: activity.document_upload_object_title)
    end

    name = activity.is_a?(WorkProgramActivity) ? activity.organization_name : activity.document_upload_object_title
    name.present? ? t("activities.document_uploads.new.activity_title", name: name) : t("activities.document_uploads.new.activity_title_generic")
  end

  # i18n-tasks-use t('activities.document_uploads.new.errors.empty')
  # i18n-tasks-use t('activities.document_uploads.new.errors.too_large')
  # i18n-tasks-use t('activities.document_uploads.new.errors.unsupported_type')
  # i18n-tasks-use t('activities.document_uploads.new.errors.upload_failed')
  # i18n-tasks-use t('activities.document_uploads.new.errors.unsupported')
  # i18n-tasks-use t('activities.document_uploads.new.errors.guardduty_threat_found')
  # i18n-tasks-use t('activities.document_uploads.new.errors.scan_rejected')
  def document_upload_error_message(client_agency, reason)
    interpolations = {
      limit: number_to_human_size(client_agency.max_document_upload_size_bytes),
      types: document_upload_allowed_types_sentence(client_agency)
    }

    # Falls back to the generic scan_rejected message for any rejection
    # reason that doesn't have its own copy yet, so the infra's lambda
    # (see emmy-infra's upload_processing module) can introduce new
    # RejectionReason tag values without requiring a matching app release.
    # Downcased because AWS-native reasons like "UNSUPPORTED" arrive
    # upper-cased, but our translation keys follow this file's existing
    # lowercase convention.
    t(
      "activities.document_uploads.new.errors.#{reason.to_s.downcase}",
      **interpolations,
      default: t("activities.document_uploads.new.errors.scan_rejected", **interpolations)
    )
  end

  def document_upload_allowed_types_sentence(client_agency)
    client_agency.allowed_document_types
      .map(&:upcase)
      .to_sentence(two_words_connector: " or ", last_word_connector: ", or ")
  end

  def show_activity?(type)
    activity_type_enabled?(type)
  end

  def employment_cards(payroll_accounts, aggregator_report, reporting_range)
    return [] unless aggregator_report

    payroll_accounts.flat_map do |account|
      account_reports = aggregator_report.find_account_reports(account.aggregator_account_id)
      account_reports.map do |account_report|
        employer_name = account_report&.employment&.employer_name || t("activities.employment.title")
        account_months = aggregator_report.monthly_summary_for_account(
          account.aggregator_account_id,
          employment_id_filter: account_report.employment_id_filter
        ) || {}
        months = account_months
          .sort_by { |month_key, _| month_key }
          .filter_map do |month_key, month_data|
          next unless active_employment_month?(month_data)

          month_date = Date.parse("#{month_key}-01")
          {
            month: month_date,
            gross_earnings: month_data[:accrued_gross_earnings].to_i,
            hours: format_decimal_amount(total_employment_hours(month_data))
          }
        end

        {
          name: employer_name,
          months: months,
          edit_path: activities_flow_income_payment_details_path(user: { account_id: account.aggregator_account_id }, from_edit: 1)
        }
      end
    end
  end

  def employment_activity_cards(activities)
    activities.map do |activity|
      months = activity.employment_activity_months.sort_by(&:month).filter_map do |month|
        next unless month.gross_income.positive? || month.hours.positive?

        {
          month: month.month,
          gross_earnings: month.gross_income * 100,
          hours: format_decimal_amount(month.hours)
        }
      end
      {
        name: activity.employer_name,
        months: months,
        edit_path: review_activities_flow_income_employment_path(id: activity.id, from_edit: 1)
      }
    end
  end

  def combined_employment_card_data(reporting_range:, payroll_accounts:, persisted_report:, employment_activities:)
    employment_cards(payroll_accounts || [], persisted_report, reporting_range) +
      employment_activity_cards(employment_activities || [])
  end

  def education_cards(activities, reporting_months)
    activities.flat_map do |activity|
      EducationActivityCardBuilder.new(
        activity: activity,
        reporting_months: reporting_months
      ).build
    end
  end

  def community_service_cards(activities)
    activities.map do |activity|
      months = activity.volunteering_activity_months.sort_by(&:month).filter_map do |activity_month|
        next unless activity_month.hours.positive?

        { month: activity_month.month, hours: format_decimal_amount(activity_month.hours) }
      end
      {
        name: activity.organization_name,
        months: months,
        edit_path: review_activities_flow_community_service_path(id: activity.id, from_edit: 1)
      }
    end
  end

  def work_program_cards(activities)
    activities.map do |activity|
      months = activity.work_program_activity_months.sort_by(&:month).filter_map do |activity_month|
        next unless activity_month.hours.positive?

        { month: activity_month.month, hours: format_decimal_amount(activity_month.hours) }
      end
      {
        name: activity.program_name,
        months: months,
        edit_path: review_activities_flow_work_program_path(id: activity.id, from_edit: 1)
      }
    end
  end

  private

  def active_employment_month?(month_data)
    month_data[:accrued_gross_earnings].to_i.positive? || total_employment_hours(month_data).positive?
  end

  def total_employment_hours(month_data)
    month_data[:total_w2_hours].to_f + month_data[:total_gig_hours].to_f
  end
end
