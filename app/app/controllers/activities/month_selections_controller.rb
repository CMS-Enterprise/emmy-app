class Activities::MonthSelectionsController < Activities::BaseController
  include NavigationTracking

  before_action :set_activity
  before_action :redirect_unless_month_selection_required
  before_action :set_reporting_months
  after_action :track_month_selection_viewed_event, only: :edit

  helper_method :activity_info_path, :month_selection_path, :track_event_prefix

  def edit
    @selected_months = @activity.selected_months
  end

  def update
    submitted_months = params.require(@activity.model_name.param_key).permit(selected_months: []).fetch(:selected_months, [])
    @selected_months = @reporting_months.select { |month| submitted_months.include?(month.iso8601) }

    if @selected_months.empty?
      @error = true
      render :edit, status: :unprocessable_content
      return
    end

    @activity.update_selected_months!(@selected_months)
    track_event(TrackEvent.const_get("#{track_event_prefix}MonthSelectionSubmitted"),
      activity_id_key => @activity.id,
      selected_months: @selected_months.map { |month| I18n.l(month, format: :month_year) }
    )
    redirect_to first_month_path
  end

  private

  def set_activity
    @activity = if community_service?
                  @flow.volunteering_activities.find(params[:community_service_id])
                else
                  @flow.job_training_activities.find(params[:job_training_id])
                end
  end

  def community_service?
    request.path_parameters.key?(:community_service_id)
  end

  def activity_info_path
    from_edit = params[:from_edit].presence
    if community_service?
      edit_activities_flow_community_service_path(id: @activity, from_edit: from_edit)
    else
      edit_activities_flow_job_training_path(id: @activity, from_edit: from_edit)
    end
  end

  def month_selection_path
    from_edit = params[:from_edit].presence
    if community_service?
      activities_flow_community_service_month_selection_path(community_service_id: @activity, from_edit: from_edit)
    else
      activities_flow_job_training_month_selection_path(job_training_id: @activity, from_edit: from_edit)
    end
  end

  def first_month_path
    from_edit = params[:from_edit].presence
    if community_service?
      edit_activities_flow_community_service_month_path(community_service_id: @activity, id: 0, from_edit: from_edit)
    else
      edit_activities_flow_job_training_month_path(job_training_id: @activity, id: 0, from_edit: from_edit)
    end
  end

  def track_event_prefix
    community_service? ? "CommunityService" : "WorkProgram"
  end

  def track_month_selection_viewed_event
    return unless response.successful?

    track_event(TrackEvent.const_get("#{track_event_prefix}MonthSelectionViewed"), activity_id_key => @activity.id)
  end

  def activity_id_key
    "#{@activity.model_name.param_key}_id".to_sym
  end

  def redirect_unless_month_selection_required
    redirect_to first_month_path unless @activity.requires_month_selection?
  end

  def set_reporting_months
    @reporting_months = @flow.reporting_months.map(&:beginning_of_month)
  end
end
