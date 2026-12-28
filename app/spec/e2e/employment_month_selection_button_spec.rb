require "rails_helper"

RSpec.describe "Employment month selection button", :js, type: :feature do
  include E2e::TestHelpers
  include_context "activity_hub"

  let(:invitation) { create(:activity_flow_invitation, client_agency_id: "sandbox") }
  let(:flow) { invitation.activity_flows.sole }
  let(:paid_work) { create(:employment_activity, activity_flow: flow, compensation_type: :paid) }
  let(:unpaid_work) { create(:employment_activity, activity_flow: flow, compensation_type: :unpaid_or_in_kind) }
  let(:button) { find_button(I18n.t("activities.employment.month_selections.edit.continue")) }
  let(:container) { find("#employment_month_selection_form fieldset") }

  before do
    set_viewport_width(1024)
    invitation.update!(development_overrides: { reporting_window_months: 3 })
    visit activities_flow_start_path(token: invitation.auth_token)
    verify_page(page, title: I18n.t("activities.entries.show.title", benefit: I18n.t("shared.benefit.sandbox")))
  end

  after do
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  def set_viewport_width(width)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
      width: width, height: 900, deviceScaleFactor: 1, mobile: width < 1024)
  end

  def expect_responsive_button
    expect(button.native.rect.width).to be < container.native.rect.width / 2

    set_viewport_width(390)
    expect(button.native.rect.width).to be_within(1).of(container.native.rect.width)
  end

  it "resizes the paid work button between desktop and mobile" do
    visit edit_activities_flow_income_employment_month_selection_path(employment_id: paid_work)
    verify_page(page, title: I18n.t("activities.employment.month_selections.edit.title", employer_name: paid_work.employer_name))
    expect_responsive_button
  end

  it "resizes the unpaid or in-kind work button between desktop and mobile" do
    visit edit_activities_flow_income_employment_month_selection_path(employment_id: unpaid_work)
    verify_page(page, title: I18n.t("activities.employment.month_selections.edit.unpaid_or_in_kind_title", employer_name: unpaid_work.employer_name))
    expect_responsive_button
  end
end
