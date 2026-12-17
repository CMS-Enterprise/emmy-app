class Activities::OverridesController < Activities::BaseController
  # The incoming link is validated here without starting it or binding it to the session.
  skip_before_action :set_flow, :ensure_activity_flow_not_yet_complete, :redirect_if_activity_invitation_used
  before_action :load_invitation
  after_action :track_override_viewed_event, only: :show

  def show
    no_store
    @flow = @cbv_flow = active_session_report
    return redirect_to activities_flow_start_path(token: @invitation.auth_token, **invitation_entry_options) unless @flow

    @confirmation = confirmation_verifier.generate(@flow.id, purpose: @invitation.id.to_s)
    return if @flow.for_invitation_recipient?(@invitation)

    applicant = @invitation.cbv_applicant
    @name = @invitation.household_member&.display_name.presence ||
      [ applicant&.first_name, applicant&.last_name ].compact_blank.join(" ").presence
  end

  def create
    return redirect_to root_path, status: :see_other unless session[:flow_type].to_s == "activity" && session[:flow_id]

    replacement = with_consistently_locked_invitations do
      if invitation_unusable?(@invitation)
        track_expired_event(@invitation)
        return redirect_to expired_invitation_path(@invitation), status: :see_other
      end
      replace_confirmed_report
    end
    return if performed?

    if replacement
      @flow = @cbv_flow = replacement
      if internal_environment? && params[:launcher_timeout].present?
        session[:launcher_timeout] = params[:launcher_timeout].to_i.minutes.to_i
      else
        session.delete(:launcher_timeout)
      end
      flash.clear
      activate_invited_flow(@invitation)
    else
      # A competing confirmation for another invitation may already have set the browser's cookie.
      request.session_options[:skip] = true
    end
    redirect_to activities_flow_entry_path, status: :see_other
  end

  def show_activity_reporting_banner?
    false
  end

  private

  def with_consistently_locked_invitations
    active_invitation = active_session_report&.activity_flow_invitation

    if active_invitation && active_invitation.id != @invitation.id
      first, second = [ @invitation, active_invitation ].sort_by(&:id)
      result = nil
      ActivityFlowInvitation.transaction do
        first.lock!
        second.lock!
        result = yield
      end
      result
    else
      @invitation.with_lock { yield }
    end
  end

  def track_override_viewed_event
    return unless request.get? && response.successful?

    track_event(TrackEvent::ActivityReportOverrideViewed, client_agency_id: @flow.cbv_applicant.client_agency_id)
  end

  def load_invitation
    @invitation = usable_invitation
  end

  def replace_confirmed_report
    active = active_session_report
    confirmed_id = confirmation_verifier.verified(params[:confirmation], purpose: @invitation.id.to_s)
    unless confirmed_id == session[:flow_id]
      redirect_to override_path, status: :see_other if active
      return
    end

    # The previous report may already have been replaced by a sibling
    # confirmation when a second request acquires the lock. If that
    # replacement has itself since been replaced again (e.g. a delayed
    # duplicate of this exact confirmation finally arrives after a
    # subsequent override moved the session on), treat it the same as
    # finding nothing: fall through to the cookie-preserving branch in
    # #create instead of reactivating a now-stale replacement.
    return @invitation.activity_flows.unreplaced.find_by(replaced_flow_id: confirmed_id) unless active

    # Activites::SummaryController#update serializes a submission by locking
    # the report's own invitation before completing it. Lock that same
    # invitation here too, not just @invitation but the *incoming* one also,
    # so an in-flight submission for this exact report can't interleave with this
    # override: whichever request gets here first finishes before the other
    # proceeds, instead of this one deleting a row the submission is mid-updated on.
    # (Skip when it's the same invitation as @invitation, the outer with_lock
    # already holds it.)
    active_invitation = active.activity_flow_invitation
    active_invitation.lock! if active_invitation && active_invitation != @invitation

    # Refetch and lock the flow itself under that invitation lock: a
    # submission that was already in flight may have completed it while we
    # waited, and a competing override confirmation may be racing to replace it.
    active = ActivityFlow.lock.find_by(id: active.id)
    return @invitation.activity_flows.unreplaced.find_by(replaced_flow_id: confirmed_id) if active.nil?
    return if active.complete? || active.replaced?

    # Keep the report for historical record keeping instead of destroying it.
    # Mark it replaced so it's no longer treated as anyone's active report
    # (see ActivityFlow.unreplaced) and so a concurrent duplicate confirmation
    # that reaches this same lock afterward see `replaced?` above and bails
    # out instead of replacing it again.
    active.update!(replaced_at: Time.current)

    event_logger.track(TrackEvent::ApplicantReplacedActivityFlow, request, {
      replaced_flow_id: active.id,
      invitation_id: @invitation.id,
      client_agency_id: @invitation.client_agency_id,
      time: Time.now.to_i
    })

    replacement = create_invited_flow(@invitation)
    replacement.update!(replaced_flow_id: active.id)

    # The remote aggregator connection isn't torn down implicitly anymore
    # (that previously happend via `active.destroy!`'s dependent: :destroy
    # cascade), so schedule it explicitly now that we know the replacement
    # succeeded. This must stay a queued job, not a direct call: it's a real
    # network request with its own timeouts, and calling it here would run
    # it while still holding the invitation/flow locks (and this request's
    # database connection) acquired above, blocking any competing submission
    # or override for as long as that request takes.
    active.payroll_accounts.pluck(:id).each do |account_id|
      DisconnectPayrollAccountJob.perform_later(account_id)
    end

    replacement
  end

  def confirmation_verifier
    Rails.application.message_verifier(:activity_flow_override)
  end

  def override_path
    activities_flow_override_path(token: @invitation.auth_token, **invitation_entry_options)
  end
  helper_method :override_path

  def current_agency
    @invitation ? agency_config[@invitation.client_agency_id] : super
  end
end
