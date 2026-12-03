class Api::DocumentScanStatusesController < ApplicationController
  include ActivityFlowInvitationUsability

  def show
    return head :not_found unless activity_hub_enabled?

    @flow = @cbv_flow = flow_class.find_by(id: session[:flow_id])

    return head :not_found if @flow.nil? || @flow.complete? ||
      activity_flow_invitation_unusable?(@flow.activity_flow_invitation)

    blob = ActiveStorage::Blob.find_signed(params[:signed_id])

    return head :not_found if blob.nil? ||
      blob.service_name != PresignedUploadService::SERVICE_NAME.to_s ||
      blob.metadata["activity_flow_id"].to_s != @flow.id.to_s

    result = DocumentScanStatusService.call(blob)

    render json: {
      status: result.status,
      error: result.rejected? ? helpers.document_upload_error_message(current_agency, result.rejection_reason) : nil
    }
  end
end
