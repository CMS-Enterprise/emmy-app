require "rails_helper"
# rubocop:disable RSpec/MultipleDescribes

RSpec.describe Activities::WorkProgramsController, type: :controller do
  include_context "activity_hub"

  render_views

  let(:activity_flow) do
    create(:activity_flow,
      volunteering_activities_count: 0,
      work_program_activities_count: 0,
      education_activities_count: 0,
      reporting_window_months: 2)
  end
  let(:work_program_activity) { create(:work_program_activity, activity_flow: activity_flow) }

  before do
    session[:flow_id] = activity_flow.id
    session[:flow_type] = :activity
  end

  # ── Creation flow ──

  describe "creation flow" do
    it "program info has no back button" do
      get :new
      expect(Capybara.string(response.body)).not_to have_link("Back")
    end

    it "review back goes to document uploads" do
      get :review, params: { id: work_program_activity.id }
      expected = new_activities_flow_work_program_document_upload_path(
        work_program_id: work_program_activity)
      expect(Capybara.string(response.body)).to have_link("Back", href: expected)
    end
  end

  # ── Edit from review ──

  describe "edit from review" do
    it "program info back goes to review" do
      get :edit, params: { id: work_program_activity.id, from_review: 1 }
      expected = review_activities_flow_work_program_path(id: work_program_activity)
      expect(Capybara.string(response.body)).to have_link("Back", href: expected)
    end

    it "program info back goes to review with from_edit when editing from hub" do
      get :edit, params: { id: work_program_activity.id, from_review: 1, from_edit: 1 }
      expected = review_activities_flow_work_program_path(id: work_program_activity, from_edit: 1)
      expect(Capybara.string(response.body)).to have_link("Back", href: expected)
    end
  end

  # ── Edit from hub ──

  describe "edit from hub" do
    it "review has no back button" do
      get :review, params: { id: work_program_activity.id, from_edit: 1 }
      expect(Capybara.string(response.body)).not_to have_link("Back")
    end
  end
end

RSpec.describe Activities::WorkPrograms::MonthsController, type: :controller do
  include_context "activity_hub"

  render_views

  let(:activity_flow) do
    create(:activity_flow,
      volunteering_activities_count: 0,
      work_program_activities_count: 0,
      education_activities_count: 0,
      reporting_window_months: 2)
  end
  let(:work_program_activity) { create(:work_program_activity, activity_flow: activity_flow) }

  before do
    session[:flow_id] = activity_flow.id
    session[:flow_type] = :activity
  end

  # ── Creation flow ──

  describe "creation flow" do
    it "month 0 back goes to program info edit" do
      get :edit, params: { work_program_id: work_program_activity.id, id: 0 }
      expected = edit_activities_flow_work_program_path(id: work_program_activity)
      expect(Capybara.string(response.body)).to have_link("Back", href: expected)
    end

    it "month 1 back goes to month 0" do
      get :edit, params: { work_program_id: work_program_activity.id, id: 1 }
      expected = edit_activities_flow_work_program_month_path(
        work_program_id: work_program_activity, id: 0)
      expect(Capybara.string(response.body)).to have_link("Back", href: expected)
    end
  end

  # ── Edit from review ──

  describe "edit from review" do
    it "month 0 back goes to review" do
      get :edit, params: { work_program_id: work_program_activity.id, id: 0, from_review: 1 }
      expected = review_activities_flow_work_program_path(id: work_program_activity)
      expect(Capybara.string(response.body)).to have_link("Back", href: expected)
    end

    it "month 1 back goes to review" do
      get :edit, params: { work_program_id: work_program_activity.id, id: 1, from_review: 1 }
      expected = review_activities_flow_work_program_path(id: work_program_activity)
      expect(Capybara.string(response.body)).to have_link("Back", href: expected)
    end
  end

  # ── Edit from hub ──

  describe "edit from hub" do
    it "month 0 back goes to review with from_edit" do
      get :edit, params: { work_program_id: work_program_activity.id, id: 0, from_review: 1, from_edit: 1 }
      expected = review_activities_flow_work_program_path(id: work_program_activity, from_edit: 1)
      expect(Capybara.string(response.body)).to have_link("Back", href: expected)
    end

    it "month 1 back goes to review with from_edit" do
      get :edit, params: { work_program_id: work_program_activity.id, id: 1, from_review: 1, from_edit: 1 }
      expected = review_activities_flow_work_program_path(id: work_program_activity, from_edit: 1)
      expect(Capybara.string(response.body)).to have_link("Back", href: expected)
    end
  end
end

RSpec.describe Activities::DocumentUploadsController, type: :controller do
  include_context "activity_hub"

  render_views

  let(:activity_flow) do
    create(:activity_flow,
      volunteering_activities_count: 0,
      work_program_activities_count: 0,
      education_activities_count: 0,
      reporting_window_months: 2)
  end
  let(:work_program_activity) { create(:work_program_activity, activity_flow: activity_flow) }

  before do
    session[:flow_id] = activity_flow.id
    session[:flow_type] = :activity
  end

  # ── Creation flow ──

  describe "creation flow" do
    it "document uploads back goes to last month" do
      get :new, params: { work_program_id: work_program_activity.id }
      expected = edit_activities_flow_work_program_month_path(
        work_program_id: work_program_activity, id: 1)
      expect(Capybara.string(response.body)).to have_link("Back", href: expected)
    end
  end
end
