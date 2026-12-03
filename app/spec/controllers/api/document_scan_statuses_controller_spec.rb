require "rails_helper"

RSpec.describe Api::DocumentScanStatusesController, type: :controller do
  include_context "activity_hub"

  let(:activity_flow) { create(:activity_flow) }
  let(:blob) do
    ActiveStorage::Blob.create_and_upload!(
      io: StringIO.new("%PDF-1.4"),
      filename: "document.pdf",
      content_type: "application/pdf",
      service_name: PresignedUploadService::SERVICE_NAME,
      metadata: { activity_flow_id: activity_flow.id }
    )
  end

  before do
    session[:flow_id] = activity_flow.id
    session[:flow_type] = :activity
  end

  def stub_scan_result(status, reason = nil)
    allow(DocumentScanStatusService).to receive(:call)
      .and_return(DocumentScanStatusService::Result.new(status, reason))
  end

  describe "GET #show" do
    it "reports a pending scan" do
      stub_scan_result(DocumentScanStatusService::PENDING)

      get :show, params: { signed_id: blob.signed_id }, format: :json

      expect(response.parsed_body).to eq("status" => "pending", "error" => nil)
    end

    it "reports a clean scan" do
      stub_scan_result(DocumentScanStatusService::CLEAN)

      get :show, params: { signed_id: blob.signed_id }, format: :json

      expect(response.parsed_body).to eq("status" => "clean", "error" => nil)
    end

    it "reports a rejected scan with a user-facing message" do
      stub_scan_result(DocumentScanStatusService::REJECTED, "UNSUPPORTED")

      get :show, params: { signed_id: blob.signed_id }, format: :json

      json = response.parsed_body
      expect(json["status"]).to eq("rejected")
      expect(json["error"]).to eq(I18n.t("activities.document_uploads.new.errors.unsupported"))
    end

    it "404s for an unknown signed id" do
      get :show, params: { signed_id: "bogus" }, format: :json

      expect(response).to have_http_status(:not_found)
    end

    context "when the activity hub is disabled" do
      it "404s" do
        stub_environment_variable("ACTIVITY_HUB_ENABLED", "false") do
          get :show, params: { signed_id: blob.signed_id }, format: :json
        end

        expect(response).to have_http_status(:not_found)
      end
    end

    context "when the activity flow is already complete" do
      before { activity_flow.update!(completed_at: Time.current) }

      it "404s" do
        get :show, params: { signed_id: blob.signed_id }, format: :json

        expect(response).to have_http_status(:not_found)
      end
    end

    context "when the flow's invitation has expired" do
      let(:activity_flow) do
        create(:activity_flow, activity_flow_invitation: create(:activity_flow_invitation, expires_at: 1.day.ago))
      end

      it "404s" do
        get :show, params: { signed_id: blob.signed_id }, format: :json

        expect(response).to have_http_status(:not_found)
      end
    end

    context "when the flow's invitation was already used and the agency disallows reuse" do
      let(:invitation) { create(:activity_flow_invitation) }
      let(:activity_flow) { create(:activity_flow, activity_flow_invitation: invitation) }

      before do
        create(:activity_flow, activity_flow_invitation: invitation, completed_at: Time.current)
        stub_client_agency_config_value(activity_flow.cbv_applicant.client_agency_id, :allow_activity_invitation_reuse, false)
      end

      it "404s" do
        get :show, params: { signed_id: blob.signed_id }, format: :json

        expect(response).to have_http_status(:not_found)
      end
    end
  end
end
