require "rails_helper"

RSpec.describe Activities::Income::EmploymentSelectionsController do
  include_context "activity_hub"

  render_views

  let(:flow) { create(:activity_flow) }
  let(:payroll_account) { create(:payroll_account, :pinwheel_fully_synced, flow: flow) }
  let!(:employment_summary_first) do
    create(:activity_flow_employment_summary,
           activity_flow: flow,
           payroll_account: payroll_account,
           employment_id: "emp_1",
           employer_name: "Employer 1",
           selected: true)
  end
  let!(:employment_summary_second) do
    create(:activity_flow_employment_summary,
           activity_flow: flow,
           payroll_account: payroll_account,
           employment_id: "emp_2",
           employer_name: "Employer 2",
           selected: true)
  end

  before do
    session[:flow_id] = flow.id
    session[:flow_type] = :activity
  end

  describe "#show" do
    it "renders the employment selection page and preserves existing selected status" do
      get :show, params: { user: { account_id: payroll_account.aggregator_account_id } }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Employer 1")
      expect(response.body).to include("Employer 2")
      expect(assigns(:employment_summaries).all? { |e| e.selected == true }).to be true
    end

    it "threads from_edit param through to payment details redirect when auto-selecting" do
      employment_summary_second.destroy
      get :show, params: { user: { account_id: payroll_account.aggregator_account_id }, from_edit: 1 }

      expect(response).to redirect_to(activities_flow_income_payment_details_path(user: { account_id: payroll_account.aggregator_account_id }, from_edit: "1"))
    end

    it "redirects to entry if account not found" do
      get :show, params: { user: { account_id: "invalid" } }
      expect(response).to redirect_to(activities_flow_entry_url)
      expect(flash[:error]).to eq("You don't have permission to access that information")
    end

    context "with only one employment" do
      before do
        employment_summary_second.destroy
      end

      it "automatically selects the employment and redirects to payment details" do
        get :show, params: { user: { account_id: payroll_account.aggregator_account_id } }

        expect(employment_summary_first.reload.selected).to be true
        expect(response).to redirect_to(activities_flow_income_payment_details_path(user: { account_id: payroll_account.aggregator_account_id }))
      end
    end
  end

  describe "#update" do
    it "updates the selected employments and redirects to payment details with from_edit" do
      patch :update, params: {
        user: { account_id: payroll_account.aggregator_account_id },
        selected_employment_ids: [ "emp_1" ],
        from_edit: 1
      }

      expect(employment_summary_first.reload.selected).to be true
      expect(employment_summary_second.reload.selected).to be false
      expect(response).to redirect_to(activities_flow_income_payment_details_path(user: { account_id: payroll_account.aggregator_account_id }, from_edit: "1"))
    end

    it "updates the selected employments and redirects to payment details" do
      patch :update, params: {
        user: { account_id: payroll_account.aggregator_account_id },
        selected_employment_ids: [ "emp_1" ]
      }

      expect(employment_summary_first.reload.selected).to be true
      expect(employment_summary_second.reload.selected).to be false
      expect(response).to redirect_to(activities_flow_income_payment_details_path(user: { account_id: payroll_account.aggregator_account_id }))
    end

    it "shows an error and re-renders if no selection is made" do
      patch :update, params: {
        user: { account_id: payroll_account.aggregator_account_id },
        selected_employment_ids: []
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response).to render_template(:show)
      expect(flash.now[:error]).to eq("Select at least one job to continue")
      expect(response.body).to include("Select at least one job to continue")
    end

    it "shows an error and re-renders if selected_employment_ids is missing" do
      patch :update, params: {
        user: { account_id: payroll_account.aggregator_account_id }
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response).to render_template(:show)
      expect(flash.now[:error]).to eq("Select at least one job to continue")
      expect(response.body).to include("Select at least one job to continue")
    end
  end
end
