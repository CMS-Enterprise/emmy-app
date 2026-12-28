class Activities::Income::PaymentDetailsController < Activities::BaseController
  include Cbv::AggregatorDataHelper

  helper_method :employer_name,
    :gross_pay,
    :employment_start_date,
    :employment_end_date,
    :employment_status,
    :pay_frequency,
    :compensation_unit,
    :compensation_amount,
    :account_comment,
    :has_income_data?

  after_action :track_viewed_event, only: :show
  after_action :track_saved_event, only: :update

  def show
    account_id = params[:user][:account_id]
    @payroll_account = @flow.payroll_accounts.find_by(aggregator_account_id: account_id)

    if @payroll_account.nil?
      return redirect_to(activities_flow_entry_url, flash: { slim_alert: { message: t("activities.income.error_no_access"), type: "error" } })
    end

    selected_employments = @flow.activity_flow_employment_summaries
                                   .where(payroll_account: @payroll_account, selected: true)
                                   .order(employment_id: :asc)

    @total_jobs_count = selected_employments.count
    selected_employment_ids = selected_employments.pluck(:employment_id)
    if selected_employment_ids.include?(params[:current_employment_id])
      @current_job_index = selected_employment_ids.index(params[:current_employment_id])&.+(1)
      @next_employment_id = selected_employment_ids.select { |id| id.present? && id > params[:current_employment_id] }.first
      selected_employments = selected_employments.where(employment_id: params[:current_employment_id])
    elsif @total_jobs_count > 1
      first_employment_id = selected_employment_ids.first
      return redirect_to activities_flow_income_payment_details_path(user: { account_id: account_id }, current_employment_id: first_employment_id)
    end
    selected_employment_ids = selected_employments.pluck(:employment_id)

    set_aggregator_report_for_account(@payroll_account)
    unless @aggregator_report.valid?(:useful_report)
      return redirect_to flow_navigator.income_sync_path(:synchronization_failures)
    end
    all_account_reports = @aggregator_report.find_account_reports(account_id)

    @payroll_account_reports = if selected_employment_ids.any?
                                 all_account_reports.select { |r| selected_employment_ids.include?(r.employment_id_filter) }
                               else
                                 [ all_account_reports.first ].compact
                               end

    if params[:current_employment_id].present?
      @payroll_account_reports = @payroll_account_reports.select { |r| r.employment_id_filter == params[:current_employment_id] }
    elsif @payroll_account_reports.length > 1
      return redirect_to activities_flow_income_payment_details_path(user: { account_id: account_id }, current_employment_id: @payroll_account_reports.first.employment_id_filter)
    elsif params[:current_employment_id].nil? &&all_account_reports.one?
      params[:current_employment_id] = @payroll_account_reports.first.employment_id_filter
    end

    if @payroll_account_reports.empty?
      Rails.logger.error("No account reports found for payroll account #{@payroll_account.id} flow: #{@flow.id}")
      return redirect_to flow_navigator.income_sync_path(:synchronization_failures)
    end

    @account_comment = if params[:current_employment_id].present?
                         @payroll_account.payroll_account_notes.find_by(employment_id: params[:current_employment_id])&.notes
                       else
                         @payroll_account.additional_information
                       end
    # Ensure it's not nil for the view, but we don't want to fallback to additional_information here
    # if it's a specific employment.
    @account_comment ||= "" if params[:current_employment_id].present?
    @payment_details_path = flow_navigator.income_sync_path(:payment_details)
  end

  def update
    account_id = params[:user][:account_id]
    @payroll_account = @flow.payroll_accounts.find_by(aggregator_account_id: account_id)

    if @payroll_account.nil?
      return redirect_to(activities_flow_entry_url, flash: { slim_alert: { message: t("activities.income.error_no_access"), type: "error" } })
    end

    @payment_details_saved = @payroll_account.update(payroll_account_params.except(:additional_information))

    if @payment_details_saved
      employment_id = params[:current_employment_id].presence
      notes = @payroll_account.payroll_account_notes.find_or_initialize_by(employment_id: employment_id)
      notes.update(notes: payroll_account_params[:additional_information])
      @payroll_account.update(additional_information: @payroll_account.payroll_account_notes.pluck(:notes).compact.join("\n\n"))
    end

    if params[:next_employment_id].present?
      redirect_to activities_flow_income_payment_details_path(user: { account_id: account_id }, current_employment_id: params[:next_employment_id])
    else
      publish_activity(@payroll_account, activity_type: :employment)
      redirect_to next_path
    end
  end

  private

  def has_income_data?
    @payroll_account.job_succeeded?("income")
  end

  def has_employment_data?
    @payroll_account.job_succeeded?("employment")
  end

  def has_paystubs_data?
    @payroll_account.job_succeeded?("paystubs")
  end

  def employer_name(report)
    return I18n.t("activities.income.payment_details.show.unknown") unless has_employment_data?

    report.employment.employer_name
  end

  def employment_start_date(report)
    return I18n.t("activities.income.payment_details.show.unknown") unless has_employment_data?

    report.employment.start_date
  end

  def employment_end_date(report)
    return I18n.t("activities.income.payment_details.show.unknown") unless has_employment_data?

    report.employment.termination_date
  end

  def employment_status(report)
    return I18n.t("activities.income.payment_details.show.unknown") unless has_employment_data?

    report.employment.status&.humanize
  end

  def pay_frequency(report)
    return I18n.t("activities.income.payment_details.show.unknown") unless has_income_data?

    report.income.pay_frequency&.humanize
  end

  def compensation_unit(report)
    return I18n.t("activities.income.payment_details.show.unknown") unless has_income_data?

    report.income.compensation_unit
  end

  def compensation_amount(report)
    return I18n.t("activities.income.payment_details.show.unknown") unless has_income_data?

    report.income.compensation_amount
  end

  def gross_pay(report)
    return I18n.t("activities.income.payment_details.show.unknown") unless has_paystubs_data?

    report.paystubs
          .map { |paystub| paystub.gross_pay_amount.to_i }
          .reduce(:+)
  end

  def track_viewed_event
    return unless response.successful? && @payroll_account_reports.present?

    track_event(TrackEvent::ApplicantViewedPaymentDetails, {
      time: Time.now.to_i,
      activity_flow_id: @flow.id,
      aggregator_account_id: @payroll_account.id,
      employment_count: @payroll_account_reports.length,
      has_employment_data: has_employment_data?,
      has_paystubs_data: has_paystubs_data?,
      has_income_data: has_income_data?
    })
  end

  def track_saved_event
    return unless response.redirect? && @payment_details_saved

    comment_data = @payroll_account&.additional_information

    track_event(TrackEvent::ApplicantSavedPaymentDetails, {
      time: Time.now.to_i,
      activity_flow_id: @flow.id,
      additional_information_length: comment_data ? comment_data.length : 0
    })
  end

  def payroll_account_params
    params.require(:payroll_account).permit(:additional_information)
  end
end
