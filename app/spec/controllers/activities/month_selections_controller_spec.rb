require "rails_helper"

RSpec.describe Activities::MonthSelectionsController, type: :controller do
  include_context "activity_hub"

  let(:activity_flow) do
    create(:activity_flow,
      activity_flow_invitation: create(:activity_flow_invitation),
      volunteering_activities_count: 0,
      job_training_activities_count: 0,
      education_activities_count: 0,
      reporting_window_months: 3)
  end
  let(:first_month) { activity_flow.reporting_months.first }
  let(:last_month) { activity_flow.reporting_months.last }
  let(:volunteering_activity) do
    create(:volunteering_activity, activity_flow: activity_flow, selected_months: [ first_month, last_month ])
  end

  before do
    session[:flow_id] = activity_flow.id
    session[:flow_type] = :activity
    create(:volunteering_activity_month, volunteering_activity: volunteering_activity, month: first_month, hours: 15)
    create(:volunteering_activity_month, volunteering_activity: volunteering_activity, month: last_month, hours: 20)
  end

  it "keeps hours only for months that are still selected" do
    patch :update, params: {
      community_service_id: volunteering_activity.id,
      from_edit: 1,
      volunteering_activity: { selected_months: [ "", last_month.iso8601 ] }
    }

    expect(volunteering_activity.reload.selected_months).to eq([ last_month ])
    expect(volunteering_activity.activity_months.sole).to have_attributes(month: last_month, hours: 20)
    expect(response).to redirect_to(edit_activities_flow_community_service_month_path(
      community_service_id: volunteering_activity, id: 0, from_edit: 1))
  end
end
