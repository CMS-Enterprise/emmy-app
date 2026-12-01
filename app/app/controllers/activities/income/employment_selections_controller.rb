class Activities::Income::EmploymentSelectionsController < Activities::BaseController
  before_action :set_payroll_account

  def show
    if @payroll_account.nil?
      return redirect_to(activities_flow_entry_url, flash: { slim_alert: { message: t("activities.income.error_no_access"), type: "error" } })
    end

    # Ensure employment summaries are persisted from the report
    ActivityFlowEmploymentSummary.by_account_with_fallback(activity_flow: @flow)

    @employment_summaries = @flow.activity_flow_employment_summaries.where(payroll_account: @payroll_account)

    if @employment_summaries.empty?
       return redirect_to flow_navigator.income_sync_path(:payment_details, user: { account_id: @payroll_account.aggregator_account_id })
    elsif @employment_summaries.size == 1
       @employment_summaries.first.update(selected: true)
       return redirect_to flow_navigator.income_sync_path(:payment_details, user: { account_id: @payroll_account.aggregator_account_id })
    end
  end

  def update
    if @payroll_account.nil?
      return redirect_to(activities_flow_entry_url, flash: { slim_alert: { message: t("activities.income.error_no_access"), type: "error" } })
    end

    selected_ids = Array(params[:selected_employment_ids]).map(&:to_s)

    @flow.activity_flow_employment_summaries.where(payroll_account: @payroll_account).each do |summary|
      summary.update(selected: selected_ids.include?(summary.employment_id))
    end

    redirect_to flow_navigator.income_sync_path(:payment_details, user: { account_id: @payroll_account.aggregator_account_id })
  end

  private

  def set_payroll_account
    account_id = params[:user][:account_id]
    @payroll_account = @flow.payroll_accounts.find_by(aggregator_account_id: account_id)
  end
end
