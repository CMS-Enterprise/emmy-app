require "rails_helper"

RSpec.describe "Employment-focused payment details layout", :js, type: :feature do
  include E2e::TestHelpers
  include PinwheelApiHelper
  include_context "activity_hub"

  let(:account_id) { "03e29160-f7e7-4a28-b2d8-813640e030d3" }
  let(:invitation) { create(:activity_flow_invitation, employment_focused: true) }

  around do |example|
    original_size = page.current_window.size
    page.current_window.resize_to(1440, 900)
    example.run
  ensure
    page.current_window.resize_to(*original_size)
  end

  before do
    pinwheel_stub_request_identity_response
    pinwheel_stub_request_end_user_accounts_response
    pinwheel_stub_request_end_user_account_response
    pinwheel_stub_request_platform_response
    pinwheel_stub_request_income_metadata_response
    pinwheel_stub_request_employment_info_response
    pinwheel_stub_request_end_user_paystubs_response
    invitation.update!(development_overrides: { reporting_window_months: 1, reporting_window_start: "2026-10-01" })
    visit activities_flow_start_path(token: invitation.auth_token)
    verify_page(page, title: I18n.t("activities.entries.show.employment_focused.header"))
    create(:payroll_account, :pinwheel_fully_synced, flow: invitation.activity_flows.sole, aggregator_account_id: account_id)
    visit activities_flow_income_payment_details_path(user: { account_id: account_id })
    verify_page(page, title: I18n.t("activities.income.payment_details.show.header", employer_name: ""))
  end

  it "expands employment information and monthly tables to the available desktop width" do
    take_percy_snapshot("Employment reporting - connected employer details")
    tables = page.all("table.maxw-none")
    expect(tables.size).to eq(2)
    tables.each do |table|
      dimensions = page.evaluate_script(<<~JS, table)
        [arguments[0].getBoundingClientRect().width,
         arguments[0].parentElement.getBoundingClientRect().width]
      JS
      expect(dimensions.first).to be_within(1).of(dimensions.last)
    end
  end
end
