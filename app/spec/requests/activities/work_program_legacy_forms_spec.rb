require "rails_helper"

RSpec.describe "Work program forms opened before the rename", type: :request do
  include_context "activity_hub"

  let(:invitation) { create(:activity_flow_invitation, client_agency_id: "sandbox", verification_range: "last_12_complete_months") }
  let(:flow) { invitation.activity_flows.sole }

  before { get activities_flow_start_path(token: invitation.auth_token) }

  it "saves the original activity form and continues on the work program URL" do
    post "/activities/job_training", params: { job_training_activity: { organization_name: "Career Center", program_name: "Career Prep" } }

    program = flow.work_program_activities.sole
    expect(response).to redirect_to(edit_activities_flow_work_program_month_selection_path(work_program_id: program.id))
  end

  it "saves hours from an open monthly form to the existing activity" do
    program = create(:work_program_activity, activity_flow: flow)
    patch "/activities/job_training/#{program.id}/months/0", params: { job_training_activity_month: { hours: "6.5" }, from_review: "1" }

    expect(program.activity_months.sole.hours).to eq(6.5)
    expect(response).to redirect_to(review_activities_flow_work_program_path(id: program.id))
  end

  context "with an open month picker" do
    let(:program) { create(:work_program_activity, activity_flow: flow, draft: true, selected_months: []) }
    let(:month) { flow.reporting_months.last }

    it "saves an open month picker and continues on the work program hours URL" do
      patch "/activities/job_training/#{program.id}/month_selection", params: { job_training_activity: { selected_months: [ month.iso8601 ] } }

      expect(program.reload.selected_months).to eq([ month ])
      expect(response).to redirect_to(edit_activities_flow_work_program_month_path(work_program_id: program.id, id: 0))
    end
  end
end
