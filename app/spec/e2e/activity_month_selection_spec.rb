require "rails_helper"

RSpec.describe "Activity month selection", :js, type: :feature do
  include E2e::TestHelpers
  include_context "activity_hub"

  let(:invitation) { create(:activity_flow_invitation, client_agency_id: "sandbox", verification_range: "last_12_complete_months") }
  let(:flow) { invitation.activity_flows.last }
  let(:selection_scope) { "activities.month_selections.edit" }

  before do
    allow(EventTrackingJob).to receive(:perform_later).and_call_original
    visit activities_flow_start_path(token: invitation.auth_token)
    verify_page(page, title: I18n.t("activities.entries.show.title", benefit: I18n.t("shared.benefit.sandbox")))
    flow.update!(created_at: Time.zone.local(2026, 1, 26))
    click_link I18n.t("activities.entries.show.continue")
    verify_page(page, title: I18n.t("activities.hub.title"))
  end

  it "records work program hours for the selected months in order" do # rubocop:disable RSpec/ExampleLength
    organization_name = "Career Center"
    program_name = "Resume Workshop"
    hours_scope = "activities.work_programs.hours_input"
    selection_title = I18n.t("activities.work_programs.month_selection.title", organization: program_name)
    first_month = flow.reporting_months.first
    last_month = flow.reporting_months.last
    expect(flow).to have_attributes(reporting_window_months: 12, required_month_count: 1)

    within("[data-activity-type='work_programs']") { click_button I18n.t("activities.hub.add") }
    verify_page(page, title: I18n.t("activities.work_programs.new.title"))
    fill_in I18n.t("activities.work_programs.form.organization_name"), with: organization_name
    fill_in I18n.t("activities.work_programs.form.program_name"), with: program_name
    click_button I18n.t("activities.work_programs.form.continue")
    verify_page(page, title: selection_title)
    take_percy_snapshot("Work program - select reporting months")

    click_button I18n.t("#{selection_scope}.continue")
    expect(page).to have_text(I18n.t("#{selection_scope}.error_body"))
    verify_page(page, title: selection_title)
    check I18n.l(last_month, format: :month_year), allow_label_click: true
    check I18n.l(first_month, format: :month_year), allow_label_click: true
    click_button I18n.t("#{selection_scope}.continue")

    verify_hours_page(program_name, first_month, current: 1, total: 2)
    take_percy_snapshot("Work program - selected month hours")
    enter_hours(hours_scope, "0")
    expect(page).to have_selector(".usa-error-message", text: I18n.t("activities.selected_month_hours.field_error"))
    verify_hours_page(program_name, first_month, current: 1, total: 2)
    within(".usa-alert--info") { find("a").click }
    verify_page(page, title: selection_title)
    expect(page).to have_checked_field(I18n.l(first_month, format: :month_year), visible: :all)
    click_button I18n.t("#{selection_scope}.continue")
    verify_hours_page(program_name, first_month, current: 1, total: 2)
    enter_hours(hours_scope, "12.5")
    verify_hours_page(program_name, last_month, current: 2, total: 2)
    enter_hours(hours_scope, "8")

    verify_page(page, title: I18n.t("activities.document_uploads.new.title", name: program_name))
    click_link I18n.t("activities.activity_header_component.back")
    verify_hours_page(program_name, last_month, current: 2, total: 2)

    activity = flow.work_program_activities.sole
    expect(activity.activity_months.order(:month).pluck(:month, :hours)).to eq([ [ first_month, 12.5 ], [ last_month, 8 ] ])
    expect(EventTrackingJob).to have_received(:perform_later).with(
      TrackEvent::WorkProgramMonthSelectionSubmitted, anything,
      hash_including(work_program_activity_id: activity.id, selected_months: [ first_month, last_month ].map { |month| I18n.l(month, format: :month_year) })
    ).twice
  end

  it "reviews and edits community service hours for the selected month" do # rubocop:disable RSpec/ExampleLength
    organization = "Helping Hands"
    hours_scope = "activities.community_service.hours_input"
    selected_month = flow.reporting_months.second

    within("[data-activity-type='community_service']") { click_button I18n.t("activities.hub.add") }
    verify_page(page, title: I18n.t("activities.community_service.new_title"))
    fill_in I18n.t("activities.community_service.organization_name"), with: organization
    click_button I18n.t("activities.community_service.continue")
    verify_page(page, title: I18n.t("activities.community_service.month_selection.title", organization: organization))
    take_percy_snapshot("Community service - select reporting months")
    check I18n.l(selected_month, format: :month_year), allow_label_click: true
    click_button I18n.t("#{selection_scope}.continue")
    verify_hours_page(organization, selected_month, current: 1, total: 1)
    take_percy_snapshot("Community service - selected month hours")
    enter_hours(hours_scope, "15")

    verify_page(page, title: I18n.t("activities.document_uploads.new.title", name: organization))
    click_button I18n.t("activities.document_uploads.new.continue")
    click_button I18n.t("activities.document_uploads.new.empty_confirmation.continue")
    review_title = I18n.t("activities.community_service.review.title", organization_name: organization)
    verify_page(page, title: review_title)
    month_edit_label = I18n.t("shared.edit_month", month: I18n.l(selected_month, format: :month_year))
    find("a[aria-label='#{month_edit_label}']").click
    verify_hours_page(organization, selected_month, current: 1, total: 1)
    fill_in I18n.t("#{hours_scope}.selected_month_hours_label"), with: "20"
    click_button I18n.t("activities.hub.save")
    verify_page(page, title: review_title)

    activity = flow.volunteering_activities.sole
    expect(activity.activity_months.sole).to have_attributes(month: selected_month, hours: 20)
  end

  context "when changing the selected month on published community service" do
    let(:old_month) { flow.reporting_months.first }
    let(:new_month) { flow.reporting_months.second }
    let(:activity) { create(:volunteering_activity, activity_flow: flow, selected_months: [ old_month ]) }
    let(:organization) { activity.organization_name }
    let(:hours_scope) { "activities.community_service.hours_input" }

    before do
      activity.activity_months.create!(month: old_month, hours: 5)
      visit activities_flow_root_path
      verify_page(page, title: I18n.t("activities.hub.title"))
      within("[data-activity-type='community_service']") { find("[data-hub-action='edit']").click }
      verify_page(page, title: I18n.t("activities.community_service.review.title", organization_name: organization))
      find("a[aria-label='#{I18n.t("shared.edit_month", month: I18n.l(old_month, format: :month_year))}']").click
      verify_hours_page(organization, old_month, current: 1, total: 1)
      fill_in I18n.t("#{hours_scope}.selected_month_hours_label"), with: "0"
      click_button I18n.t("activities.hub.save")
      verify_hours_page(organization, old_month, current: 1, total: 1)
      within(".usa-alert--info") { find("a").click }
      verify_page(page, title: I18n.t("activities.community_service.month_selection.title", organization: organization))
      uncheck I18n.l(old_month, format: :month_year), allow_label_click: true
      check I18n.l(new_month, format: :month_year), allow_label_click: true
      click_button I18n.t("#{selection_scope}.continue")
      verify_hours_page(organization, new_month, current: 1, total: 1)
    end

    it "discards the replacement month and keeps the saved hours when exiting" do
      click_link I18n.t("activities.activity_header_component.exit")
      click_link I18n.t("activities.activity_header_component.modal.exit_link")
      verify_page(page, title: I18n.t("activities.hub.title"))

      expect(activity.reload.pending_month_edit).to be_nil
      expect(activity.selected_months).to eq([ old_month ])
      expect(activity.activity_months.sole).to have_attributes(month: old_month, hours: 5)
    end

    context "when another tab has entered hours for the replacement month" do
      before do
        hours_url = page.current_url
        within_window open_new_window do
          visit hours_url
          verify_hours_page(organization, new_month, current: 1, total: 1)
          enter_hours(hours_scope, "8")
          verify_page(page, title: I18n.t("activities.document_uploads.new.title", name: organization))
        end
      end

      it "keeps the newer edit when exiting from the older tab" do
        click_link I18n.t("activities.activity_header_component.exit")
        click_link I18n.t("activities.activity_header_component.modal.exit_link")
        verify_page(page, title: I18n.t("activities.hub.title"))

        expect(activity.reload.editable_months).to eq([ new_month ])
        expect(activity.editable_month_record(new_month).hours).to eq(8)
        expect(activity.activity_months.sole).to have_attributes(month: old_month, hours: 5)
      end
    end
  end

  def verify_hours_page(organization, month, current:, total:)
    indicator = I18n.t("activities.selected_month_hours.month_indicator", current: current, total: total)
    expect(page).to have_selector(".month-indicator", text: "#{indicator} #{I18n.l(month, format: :month)}")
    verify_page(page, title: I18n.t("activities.selected_month_hours.heading", organization: organization))
  end

  def enter_hours(scope, hours)
    fill_in I18n.t("#{scope}.selected_month_hours_label"), with: hours
    click_button I18n.t("#{scope}.continue")
  end
end
