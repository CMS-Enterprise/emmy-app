# frozen_string_literal: true

# Presents persisted data through the same interface as an aggregator report for views and components
class PersistedReportAdapter
  attr_reader :flow

  def initialize(flow)
    @flow = flow
    @monthly_data = flow.monthly_summaries_by_account_with_fallback
    @employment_data = flow.employment_summaries_by_account_with_fallback
  end

  def find_account_report(account_id)
    find_account_reports(account_id).first
  end

  def find_account_reports(account_id)
    sources = Array.wrap(@employment_data[account_id])
    return [] if sources.empty?

    sources.map do |source|
      AccountReport.new(
        paystubs: [],
        income: Income.new(
          pay_frequency: source[:pay_frequency],
          compensation_amount: source[:compensation_amount],
          compensation_unit: source[:compensation_unit]
        ),
        employment_matching_id: source[:employer_id],
        identity: nil,
        employment: Employment.new(
          employer_name: source[:employer_name],
          employment_type: (source[:employment_type] || "w2").to_sym,
          employer_phone_number: source[:employer_phone_number],
          employer_address: source[:employer_address],
          status: source[:employment_status],
          start_date: source[:employment_start_date],
          termination_date: source[:employment_termination_date],
        )
      )
    end
  end

  def summarize_by_month(from_date: nil, to_date: nil)
    @monthly_data.transform_values do |months|
      months
        # A month only has real activity if it has paychecks (w2) or gig
        # hours (gig) — paychecks_count alone misses gig-only accounts,
        # since gig workers never have paychecks.
        .select { |_month, summary| summary[:paychecks_count].to_i > 0 || summary[:total_gig_hours].to_f > 0 }
        .sort_by { |month, _summary| month }.reverse.to_h
        .transform_values { |summary| build_month_summary(summary) }
    end
  end

  def monthly_summary_for_account(account_id, employment_matching_id: nil)
    summary = summarize_by_month
    if employment_matching_id.present?
      summary["#{account_id}_#{employment_matching_id}"] || summary[account_id]
    else
      summary[account_id]
    end
  end

  private

  def build_month_summary(summary)
    count = summary[:paychecks_count].to_i
    gig_count = summary[:total_gig_hours].to_f > 0 ? [ count, 1 ].max : count
    {
      accrued_gross_earnings: summary[:accrued_gross_earnings],
      total_w2_hours: summary[:total_w2_hours],
      total_gig_hours: summary[:total_gig_hours],
      total_mileage: summary[:total_mileage],
      paystubs: Array.new(count),
      gigs: Array.new(gig_count),
      partial_month_range: { is_partial_month: false, description: nil }
    }
  end

  Employment = Struct.new(
    :employer_name,
    :employment_type,
    :employer_phone_number,
    :employer_address,
    :status,
    :start_date,
    :termination_date,
    keyword_init: true
  )
  Income = Struct.new(
    :pay_frequency,
    :compensation_amount,
    :compensation_unit,
    keyword_init: true
  )
  AccountReport = Struct.new(:paystubs, :income, :identity, :employment, :employment_matching_id, keyword_init: true)
end
