require "rails_helper"

RSpec.describe "NSC enrollment statuses", :js, type: :feature do
  include E2e::TestHelpers
  include_context "activity_hub"

  let(:invitation) { create(:activity_flow_invitation) }
  let(:flow) { invitation.activity_flows.order(:created_at).last }
  let(:education) { create(:education_activity, activity_flow: flow) }
  let(:enrollment_codes) { %w[Y W] }
  let(:other_school) { nil }

  before do
    visit activities_flow_start_path(token: invitation.auth_token)
    verify_page(page, title: I18n.t("activities.entries.show.title", benefit: I18n.t("shared.benefit.sandbox")))
    flow.update!(identity: create(:identity, :nsc_lynette), created_at: Date.new(2024, 7, 15), reporting_window_months: 6)
    nsc_stub_token_request
    nsc_stub_request_education_search_response("lynette") do |response|
      enrollment = response.fetch("enrollmentDetails").first
      template = enrollment.fetch("enrollmentData").first
      if other_school
        additional = enrollment.deep_dup
        additional["officialSchoolName"] = other_school
        additional["enrollmentData"] = [ template.merge("enrollmentStatus" => "Y", "schoolCertifiedOnDate" => "2024-06-15") ]
        response["enrollmentDetails"] << additional
      end
      enrollment["enrollmentData"] = enrollment_codes.map do |code|
        template.merge("enrollmentStatus" => code,
          "schoolCertifiedOnDate" => code == "W" ? "2024-07-01" : "2024-06-01")
      end
    end
    NscDataFetcherService.new(education_activity: education, environment: :test).fetch
    visit activities_flow_education_path(id: education)
    verify_page(page, title: I18n.t("activities.education.edit.header"), wait: 10)
  end

  it "continues directly to the hub after a withdrawal supersedes enrollment" do
    click_button I18n.t("activities.education.edit.continue")
    verify_page(page, title: I18n.t("activities.hub.title"))
    expect(page).to have_current_path(activities_flow_root_path)
    expect(education.reload).not_to be_draft
  end

  context "with a newer withdrawal at one school and current enrollment at another" do
    let(:other_school) { "Other College" }

    it "collects supplemental details for the current school and continues to document upload" do
      click_button I18n.t("activities.education.edit.continue")
      verify_page(page, title: I18n.t("activities.education.term_credit_hours.heading", school_name: other_school))
      select I18n.t("activities.education.add_your_term.edit.enrollment_status_options.less_than_half_time"),
        from: I18n.t("activities.education.add_your_term.edit.enrollment_status")
      fill_in I18n.t("activities.education.add_your_term.edit.credit_hours"), with: "3"
      click_button I18n.t("activities.education.term_credit_hours.continue")
      # Match the existing document-upload specs' heading-order exception.
      verify_page(page, title: I18n.t(education.document_upload_title_i18n_key, name: education.document_upload_object_title),
        skip_axe_rules: %w[heading-order])
      expect(page).to have_current_path(new_activities_flow_education_document_upload_path(education_id: education))
    end
  end

  context "when NSC returns only enrolled" do
    let(:enrollment_codes) { %w[Y] }
    let(:term) { education.nsc_enrollment_terms.sole }

    it "collects supplemental details and lets the applicant edit their enrollment status" do
      term.update!(credit_hours: 0)
      create(:nsc_enrollment_term, education_activity: education, enrollment_status: "half_time")
      visit edit_activities_flow_education_term_credit_hour_path(education_id: education, id: 0, from_review: 1, from_edit: 1)
      heading = I18n.t("activities.education.term_credit_hours.heading", school_name: term.school_name.titlecase)
      status_label = I18n.t("activities.education.add_your_term.edit.enrollment_status")
      hours_label = I18n.t("activities.education.add_your_term.edit.credit_hours")
      no_classes_label = I18n.t("activities.education.term_credit_hours.no_hours_checkbox", school_name: term.school_name.titlecase)
      verify_page(page, title: heading)

      expect(page).to have_field(no_classes_label, checked: true, visible: :all)
      select I18n.t("activities.education.add_your_term.edit.enrollment_status_options.less_than_half_time"), from: status_label
      expect(page).to have_field(no_classes_label, checked: false, visible: :all)
      expect(page).to have_field(hours_label, with: "")
      fill_in hours_label, with: "2.5"
      select I18n.t("activities.education.add_your_term.edit.enrollment_status_options.full_time"), from: status_label
      expect(page).to have_no_field(hours_label)
      check no_classes_label, allow_label_click: true
      expect(page).to have_select(status_label, selected: I18n.t("activities.education.add_your_term.edit.select_one"))
      select I18n.t("activities.education.add_your_term.edit.enrollment_status_options.unknown"), from: status_label
      expect(page).to have_field(hours_label, with: "")
      fill_in hours_label, with: "2.5"
      click_button I18n.t("activities.hub.save")
      verify_page(page, title: I18n.t("activities.education.review.title_no_school_name"))
      expect(term.reload).to have_attributes(enrollment_status: "enrolled", supplemental_enrollment_status: "unknown", credit_hours: BigDecimal("2.5"))

      click_link I18n.t("activities.education.review.edit")
      verify_page(page, title: heading)
      expect(page).to have_select(status_label, selected: I18n.t("activities.education.add_your_term.edit.enrollment_status_options.unknown"))
      select I18n.t("activities.education.add_your_term.edit.enrollment_status_options.half_time"), from: status_label
      click_button I18n.t("activities.hub.save")
      verify_page(page, title: I18n.t("activities.education.review.title_no_school_name"))
      expect(term.reload).to have_attributes(enrollment_status: "enrolled", supplemental_enrollment_status: "half_time", credit_hours: nil)
    end
  end
end
