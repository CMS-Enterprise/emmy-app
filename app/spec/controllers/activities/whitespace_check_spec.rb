require "rails_helper"

RSpec.describe Activities::ActivitiesController, type: :controller do
  include_context "activity_hub"
  render_views

  let(:activity_flow) { create(:activity_flow, volunteering_activities_count: 1) }

  before do
    session[:flow_id] = activity_flow.id
    session[:flow_type] = :activity
  end

  it "shows raw html around hours_calculated" do
    get :index
    body = response.body
    idx = body.index("For unpaid work")
    puts body[idx-50, 400].inspect
  end
end
