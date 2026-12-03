# Shared rule for whether an ActivityFlowInvitation can still be used.
#
# An invitation stops being usable once it has expired, or once it has
# already been used to complete a flow and the client agency doesn't allow
# invitation reuse. Included by Activities::BaseController (which redirects a
# full page load away from an unusable invitation) and
# Api::DocumentScanStatusesController (which 404s a JSON poll instead of
# redirecting), so the rule can't drift out of sync between the two.
module ActivityFlowInvitationUsability
  extend ActiveSupport::Concern

  def activity_flow_invitation_unusable?(invitation)
    return false unless invitation

    agency = Rails.application.config.client_agencies[invitation.client_agency_id]
    invitation.expired? || (!agency.allow_activity_invitation_reuse && invitation.used?)
  end
end
