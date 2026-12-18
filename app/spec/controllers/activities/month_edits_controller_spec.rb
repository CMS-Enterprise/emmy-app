require "rails_helper"

RSpec.describe Activities::MonthEditsController, type: :controller do
  include_context "activity_hub"

  let(:activity_flow) do
    create(:activity_flow, activity_flow_invitation: create(:activity_flow_invitation),
      reporting_window_type: "renewal", reporting_window_months: 3)
  end
  let(:saved_month) { activity_flow.reporting_months.first }
  let(:replacement_month) { activity_flow.reporting_months.second }
  let(:activity) { create(:employment_activity, activity_flow: activity_flow, selected_months: [ saved_month ]) }
  let(:discard_params) { { activity_type: :employment, activity_id: activity.id } }

  before do
    session[:flow_id] = activity_flow.id
    session[:flow_type] = :activity
    activity.activity_months.create!(month: saved_month, hours: 5, gross_income: "124.56")
    activity.select_months_for_edit!([ replacement_month ])
    record = activity.editable_month_record(replacement_month)
    record.assign_attributes(hours: "7.5", gross_income: "200.25")
    activity.save_month_for_edit!(record)
  end

  describe "DELETE #destroy" do
    it "discards a matching revision and keeps the saved month, hours, and income" do
      delete :destroy, params: discard_params.merge(month_edit_revision: activity.month_edit_revision)

      expect(response).to redirect_to(activities_flow_root_path)
      expect(activity.reload.pending_month_edit).to be_nil
      expect(activity.selected_months).to eq([ saved_month ])
      expect(activity.activity_months.sole).to have_attributes(month: saved_month, hours: 5, gross_income: 124.56)
    end

    it "keeps the pending values when the revision is missing" do
      delete :destroy, params: discard_params

      expect(response).to redirect_to(activities_flow_root_path)
      expect(activity.reload.editable_month_record(replacement_month)).to have_attributes(hours: 7.5, gross_income: 200.25)
    end

    context "when the pending edit has been updated since the form was rendered" do
      before do
        previous_revision = activity.month_edit_revision
        record = activity.editable_month_record(replacement_month)
        record.assign_attributes(hours: 8, gross_income: 250)
        activity.save_month_for_edit!(record)
        delete :destroy, params: discard_params.merge(month_edit_revision: previous_revision)
      end

      it "returns to the hub and preserves the newer pending hours and income" do
        expect(response).to redirect_to(activities_flow_root_path)
        expect(activity.reload.editable_months).to eq([ replacement_month ])
        expect(activity.editable_month_record(replacement_month)).to have_attributes(hours: 8, gross_income: 250)
      end
    end
  end
end
