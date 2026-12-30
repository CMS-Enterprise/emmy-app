class Activities::BaseController < FlowController
  include ActivityFlowInvitationUsability

  before_action :redirect_unless_activity_hub_enabled, :set_flow
  before_action :ensure_activity_flow_not_yet_complete
  before_action :redirect_if_activity_invitation_used

  helper_method :current_identity, :progress_calculator, :discard_month_edit_path

  # Infer the `Identity` that is associated with the current request
  #
  # @return [Identity, nil] An Identity instance that may or may not
  #   already exist in the database. nil if no identity is associated
  #   with this request
  def current_identity
    @flow&.identity
  end

  # Infer the current {Identity} from this request and redirect back
  # to the activity hub if nil.
  #
  # @return [Identity]
  def current_identity!
    current_identity || redirect_to(
      activities_flow_root_path,
      flash: { alert: t("activities.error_no_identity") }
    )
  end

  def show_activity_reporting_banner?
    true
  end

  private

  def discard_month_edit_path(activity)
    return unless activity.respond_to?(:month_edit_revision) && activity.month_edit_revision

    activities_flow_month_edit_path(
      activity_type: activity.class.activity_type,
      activity_id: activity.id,
      month_edit_revision: activity.month_edit_revision
    )
  end

  def with_current_month_edit(activity)
    return yield unless activity.stage_month_edits?

    activity.with_lock do
      if activity.month_edit_revision == params[:month_edit_revision].presence
        yield
      else
        redirect_back_or_to activities_flow_root_path, allow_other_host: false, status: :see_other
        false
      end
    end
  end

  def save_activity_review(activity, activity_type:)
    with_current_month_edit(activity) do
      ensure_review_ready
      next false if performed?

      activity.transaction do
        activity.apply_month_edit!
        activity.update!(yield)
        publish_activity(activity, activity_type: activity_type)
      end
      true
    end
  end

  def active_session_report(scope = ActivityFlow.incomplete)
    return unless session[:flow_type].to_s == "activity" && session[:flow_id].present?

    flow = scope.find_by(id: session[:flow_id])
    flow unless invitation_unusable?(flow&.activity_flow_invitation)
  end

  def start_invited_flow(invitation)
    return super unless active_session_report

    redirect_to activities_flow_override_path(token: invitation.auth_token, **invitation_entry_options)
  end

  def invitation_entry_options
    params.permit(:reporting_window, :reporting_window_months, :reporting_window_start, :renewal_required_months, :launcher_timeout).to_h
  end

  def publish_activity(activity, activity_type:)
    newly_added = activity.draft?
    activity.publish!
    flash[:activity_added] = activity_type if newly_added

    if newly_added
      track_event(
        TrackEvent::HubActivityMarkedComplete,
        activity_type: activity_type
      )
    end
  end

  def redirect_if_nsc_disabled
    redirect_to new_activities_flow_education_path(education_type: params[:education_type].presence) if nsc_disabled?
  end

  def after_activity_path
    return activities_flow_root_path if @flow.employment_focused?

    progress_result = progress_calculator.overall_result
    progress_result.meets_routing_requirements ? activities_flow_summary_path : activities_flow_root_path
  end

  # Loads the data needed to render the employment-focused review page
  # (app/views/activities/activities/employment_focused_review.html.erb).
  # Shared by Activities::ActivitiesController#index and
  # Activities::SummaryController#update, since the latter needs to
  # re-render this same page when consent validation fails for an
  # employment-focused flow, instead of falling back to the generic summary.
  def load_employment_focused_review_data
    @employment_payroll_accounts = @flow.payroll_accounts.published.order(created_at: :desc).select(&:sync_succeeded?)
    @employment_activities = @flow.employment_activities.published.includes(:employment_activity_months).order(created_at: :desc)
    @persisted_report = PersistedReportAdapter.new(@flow) if @employment_payroll_accounts.any?
  end

  def progress_calculator
    return nil unless @flow

    @_progress_calculator ||= ActivityFlowProgressCalculator.new(@flow)
  end

  def flow_param
    :activity
  end

  def entry_path
    activities_flow_entry_path
  end

  def invitation_class
    ActivityFlowInvitation
  end

  def invalid_token_message
    t("activities.errors.invalid_token")
  end

  def invitation_unusable?(invitation)
    activity_flow_invitation_unusable?(invitation)
  end

  def ensure_activity_flow_not_yet_complete
    redirect_to activities_flow_success_path if @flow&.complete?
  end

  def redirect_if_activity_invitation_used
    return if @flow.nil? || @flow.complete?

    invitation = @flow.activity_flow_invitation
    return unless activity_flow_invitation_unusable?(invitation)

    track_expired_event(invitation)
    redirect_to expired_invitation_path(invitation)
  end

  def expired_invitation_path(invitation)
    activities_flow_expired_invitation_path(client_agency_id: invitation.client_agency_id)
  end

  def track_expired_event(invitation)
    event_logger.track(TrackEvent::ApplicantAccessedExpiredLinkPage, request, {
      invitation_id: invitation.id,
      cbv_applicant_id: invitation.cbv_applicant_id,
      client_agency_id: invitation.client_agency_id,
      time: Time.now.to_i
    })
  end

  # Fires when a flow starts from an invitation link, directly or after the
  # applicant confirms replacing an in-progress report. cbv_flow_id matches the
  # key every other activity event uses (Trackable). The persona properties
  # come from Flow#test_persona, so they are set only where a persona takes
  # effect (internal environments), and never carry the applicant's name.
  def track_invitation_clicked_event(invitation, flow)
    persona = flow.test_persona

    event_logger.track(TrackEvent::ApplicantClickedActivityInvitationLink, request, {
      time: Time.now.to_i,
      invitation_id: invitation.id,
      cbv_flow_id: flow.id,
      cbv_applicant_id: flow.cbv_applicant_id,
      client_agency_id: invitation.client_agency_id,
      seconds_since_invitation: (Time.now - invitation.created_at).to_i,
      flows_started_count: invitation.activity_flows.count,
      completed_reports_count: invitation.activity_flows.completed.count,
      origin: params[:origin],
      test_persona: persona&.key&.to_s,
      test_persona_mode: persona && invitation.test_persona_mode
    })
  end
end
