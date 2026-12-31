require "rails_helper"

RSpec.describe Activities::OverridesController do
  include_context "activity_hub"

  render_views

  let(:incoming) { create(:activity_flow_invitation) }
  let(:original) { create(:activity_flow_invitation) }
  let(:active) { ActivityFlow.create_from_invitation(original, SecureRandom.uuid) }
  let(:rendered) { Capybara.string(response.body) }
  let(:token) { incoming.auth_token }

  before do
    session[:flow_type] = "activity"
    session[:flow_id] = active.id
    get :show, params: { token: token }
  end

  it "offers a generic warning when the incoming invitation has no name" do
    expect(rendered).to have_selector("h2", text: I18n.t("activities.overrides.show.heading"))
    expect(rendered).to have_button(I18n.t("activities.overrides.show.confirm"))
    expect(session[:flow_id]).to eq(active.id)
    expect(incoming.activity_flows).to be_empty
  end

  it "redirects HEAD to the invitation start page when the session has no active report" do
    session.delete(:flow_id)
    head :show, params: { token: token }
    expect(response).to redirect_to(activities_flow_start_path(token: token))
  end

  describe "override page tracking" do
    let(:incoming) { create(:activity_flow_invitation, client_agency_id: "la_ldh") }
    let(:tracked_flow) { active }
    let(:perform_tracked_action) { get :show, params: { token: token } }

    it_behaves_like "tracks an event", TrackEvent::ActivityReportOverrideViewed

    it "skips tracking when the browser only requests headers" do
      expect(EventTrackingJob).not_to receive(:perform_later).with(TrackEvent::ActivityReportOverrideViewed, anything, anything)
      head :show, params: { token: token }
    end

    it "skips tracking when the user is redirected to the invitation start page" do
      session.delete(:flow_id)
      expect(EventTrackingJob).not_to receive(:perform_later).with(TrackEvent::ActivityReportOverrideViewed, anything, anything)
      get :show, params: { token: token }
    end
  end

  context "when the incoming invitation names a different member" do
    let(:incoming) { create(:activity_flow_invitation, cbv_applicant: create(:cbv_applicant, first_name: "Alex", last_name: "Rivera")) }

    it "names the incoming member in the warning" do
      expect(rendered).to have_selector("h2", text: I18n.t("activities.overrides.show.named_heading", name: "Alex Rivera"))
    end
  end

  context "when the same named member opens their link again" do
    let(:original) { create(:activity_flow_invitation, cbv_applicant: create(:cbv_applicant)) }
    let(:incoming) { original }

    it "offers the unnamed warning and starts a fresh report only after confirmation, keeping the original for historical record" do
      expect(rendered).to have_selector("h2", text: I18n.t("activities.overrides.show.heading"))
      expect(rendered).to have_no_text(original.cbv_applicant.first_name)
      confirmation = rendered.find("input[name='confirmation']", visible: :all).value
      post :create, params: { token: token, confirmation: confirmation }
      replacement = original.activity_flows.find_by(replaced_flow_id: active.id)
      expect(replacement.id).to eq(session[:flow_id])
      expect(active.reload.replaced?).to be(true)
    end
  end

  context "when another invitation identifies the same member" do
    let(:original) { create(:activity_flow_invitation, cbv_applicant: create(:cbv_applicant, individual_id: "member-1")) }
    let(:incoming) { create(:activity_flow_invitation, cbv_applicant: create(:cbv_applicant, individual_id: "member-1")) }

    it "uses the unnamed warning" do
      expect(rendered).to have_selector("h2", text: I18n.t("activities.overrides.show.heading"))
      expect(rendered).to have_no_text(incoming.cbv_applicant.first_name)
    end
  end

  describe "confirmation" do
    let!(:confirmation) { rendered.find("input[name='confirmation']", visible: :all).value }
    let!(:draft) { create(:volunteering_activity, activity_flow: active) }

    def confirm
      post :create, params: { token: token, confirmation: confirmation }
    end

    it "keeps the active report and its draft for historical record, and binds the session to the incoming invitation" do
      other = ActivityFlow.create_from_invitation(original, SecureRandom.uuid)
      confirm
      expect(response).to redirect_to(activities_flow_entry_path)
      replacement = incoming.activity_flows.find_by(replaced_flow_id: active.id)
      expect(session[:flow_id]).to eq(replacement.id)
      expect(active.reload.replaced?).to be(true)
      expect(VolunteeringActivity.exists?(draft.id)).to be(true)
      expect(other.reload).to be_persisted
    end

    it "preserves the current report if an older confirmation is submitted" do
      newer = ActivityFlow.create_from_invitation(original, SecureRandom.uuid)
      session[:flow_id] = newer.id
      expect { confirm }.not_to change(ActivityFlow, :count)
      expect(session[:flow_id]).to eq(newer.id)
      expect(newer.reload).to be_persisted
    end

    it "does not destroy the report if it completes while waiting for the invitation lock" do
      completed_at = Time.current
      allow(ActivityFlow).to receive(:lock).and_wrap_original do |original_method |
        active.update!(completed_at: completed_at, confirmation_code: "SANDBOX123")
        original_method.call
      end

      expect { confirm }.not_to change(ActivityFlow, :count)
      expect(active.reload.completed_at).to be_within(0.001.seconds).of(completed_at)
    end

    it "requires the confirmation from the warning page" do
      post :create, params: { token: token }
      expect(response).to redirect_to(activities_flow_override_path(token: token))
      expect(draft.reload).to be_persisted
    end

    context "with a connected Argyle account" do
      let!(:account) { create(:payroll_account, :argyle, flow: active) }
      let(:argyle) { instance_spy(Aggregators::Sdk::ArgyleService) }

      before do
        environment = Rails.application.config.client_agencies[active.cbv_applicant.client_agency_id].argyle_environment
        allow(Aggregators::Sdk::ArgyleService).to receive(:new).with(environment).and_return(argyle)
      end

      it "schedules the remote account for deletion after replacing the report" do
        expect { confirm }.to have_enqueued_job(DisconnectPayrollAccountJob).with(account.id)
        expect(argyle).not_to have_received(:delete_account_api)

        perform_enqueued_jobs
        expect(argyle).to have_received(:delete_account_api).with(account: account.aggregator_account_id).once
      end

      it "preserves progress and the remote account if creating the replacement fails" do
        allow(ActivityFlow).to receive(:create_from_invitation).and_raise(ActiveRecord::RecordInvalid)
        expect {
          expect { confirm }.to raise_error(ActiveRecord::RecordInvalid)
        }.not_to have_enqueued_job(DisconnectPayrollAccountJob)
        expect(argyle).not_to have_received(:delete_account_api)
        expect(account.reload.flow).to eq(active)
        expect(draft.reload).to be_persisted
        expect(session[:flow_id]).to eq(active.id)
      end
    end

    it "rejects a confirmation for a different destination" do
      other = create(:activity_flow_invitation)
      post :create, params: { token: other.auth_token, confirmation: confirmation }
      expect(other.activity_flows).to be_empty
      expect(draft.reload).to be_persisted
    end

    it "rechecks expiration before deleting progress" do
      incoming.update!(expires_at: 1.second.ago)
      confirm
      expect(response).to redirect_to(activities_flow_expired_invitation_path(client_agency_id: incoming.client_agency_id))
      expect(draft.reload).to be_persisted
      expect(session[:flow_id]).to eq(active.id)
    end

    it "preserves a report submitted after the warning appeared" do
      active.update!(completed_at: Time.current)
      confirm
      expect(active.reload).to be_complete
      expect(draft.reload).to be_persisted
    end

    it "does not start a second report when confirmation is retried" do
      confirm
      replacement = incoming.activity_flows.sole
      expect { confirm }.not_to change(ActivityFlow, :count)
      expect(session[:flow_id]).to eq(replacement.id)
    end
  end
end
