class Activities::OverridesController < Activities::BaseController
  # The incoming link is validated here without starting it or binding it to the session.
  skip_before_action :set_flow, :ensure_activity_flow_not_yet_complete, :redirect_if_activity_invitation_used
  before_action :load_reports

  def show
    no_store
    @confirmation = @flow.signed_id(purpose: confirmation_purpose)
    return if @flow.for_invitation_recipient?(@invitation)

    applicant = @invitation.cbv_applicant
    @name = @invitation.household_member&.display_name.presence ||
      [ applicant&.first_name, applicant&.last_name ].compact_blank.join(" ").presence
  end

  def create
    unless params[:confirmation].present? && ActivityFlow.find_signed(params[:confirmation], purpose: confirmation_purpose) == @flow
      return redirect_to override_path, status: :see_other
    end

    replacement = @invitation.with_lock do
      if invitation_unusable?(@invitation)
        track_expired_event(@invitation)
        return redirect_to expired_invitation_path(@invitation), status: :see_other
      end
      # Another confirmation or a submission may have won since the warning was shown.
      active = ActivityFlow.incomplete.lock.find_by(id: @flow.id)
      next unless active

      active.destroy!
      create_invited_flow(@invitation)
    end

    if replacement
      session.delete(:launcher_timeout) unless internal_environment? && params[:launcher_timeout].present?
      flash.clear
      activate_invited_flow(@invitation)
    end
    redirect_to activities_flow_entry_path, status: :see_other
  end

  def show_activity_reporting_banner?
    false
  end

  private

  def load_reports
    @invitation = usable_invitation
    return unless @invitation

    @flow = @cbv_flow = active_session_report
    return if @flow

    if action_name == "show"
      redirect_to activities_flow_start_path(token: @invitation.auth_token, **invitation_entry_options)
    else
      destination = session[:flow_type].to_s == "activity" && session[:flow_id] ? activities_flow_entry_path : root_path
      redirect_to destination, status: :see_other
    end
  end

  def confirmation_purpose
    "override-activity-invitation-#{@invitation.id}"
  end

  def override_path
    activities_flow_override_path(token: @invitation.auth_token, **invitation_entry_options)
  end
  helper_method :override_path

  def current_agency
    @invitation ? agency_config[@invitation.client_agency_id] : super
  end
end
