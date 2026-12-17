require "rails_helper"

RSpec.describe Activities::ActivitiesController, type: :controller do
  include_context "activity_hub"
  render_views

  let(:activity_flow) { create(:activity_flow, volunteering_activities_count: 0, work_program_activities_count: 0, education_activities_count: 0) }

  before do
    create(:volunteering_activity, activity_flow: activity_flow)
    session[:flow_id] = activity_flow.id
    session[:flow_type] = :activity
  end

  it "debug" do
    get :index
    body = response.body
    idx = body.index("For unpaid work")
    puts "RAW: " + body[idx-5, 320].inspect

    rendered = Capybara.string(body)
    el = rendered.find("#activity-hub-added-activities-content")
    puts "CAPYBARA TEXT: " + el.text.inspect
  end
end
