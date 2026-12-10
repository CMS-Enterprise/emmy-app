class Activities::WorkPrograms::MonthsController < Activities::BaseController
  before_action :set_work_program_activity
  before_action :ensure_months_selected, only: %i[edit update]

  include SelectedMonthlyHoursInput
  include NavigationTracking

  before_action :set_back_url, only: %i[edit update]

  after_action :track_month_viewed_event, only: :edit
  after_action :track_month_submission_event, only: :update

  private

  def month_event_attributes
    {
      work_program_activity_id: @work_program_activity.id,
      month_index: @month_index,
      month: I18n.l(@current_month, format: :month_year)
    }
  end

  def track_month_viewed_event
    return unless response.successful?

    track_event(TrackEvent::WorkProgramMonthViewed, month_event_attributes)
  end

  def track_month_submission_event
    return unless @activity_month.present?

    if @error
      track_event(TrackEvent::WorkProgramMonthValidationFailed, month_event_attributes.merge(error_fields: %w[hours]))
    else
      track_event(TrackEvent::WorkProgramMonthSubmitted, month_event_attributes)
    end
  end

  def set_back_url
    @back_url = if params[:from_review].present?
                  review_activities_flow_work_program_path(
                    id: @work_program_activity,
                    from_edit: params[:from_edit].presence
                  )
                elsif @month_index > 0
                  hours_input_path(@month_index - 1, from_edit: params[:from_edit].presence)
                elsif @work_program_activity.requires_month_selection?
                  month_selection_path
                else
                  edit_activities_flow_work_program_path(id: @work_program_activity)
                end
  end

  def set_work_program_activity
    @work_program_activity = @flow.work_program_activities.find(params[:work_program_id])
  end

  def hours_input_activity
    @work_program_activity
  end

  def activity_month_param_key
    :"#{request.path_parameters.fetch(:work_program_form_key, :work_program_activity)}_month"
  end

  def hours_input_path(month_index, from_edit: nil)
    edit_activities_flow_work_program_month_path(work_program_id: @work_program_activity, id: month_index, from_edit: from_edit.presence)
  end

  def month_selection_path
    edit_activities_flow_work_program_month_selection_path(work_program_id: @work_program_activity, from_edit: params[:from_edit].presence)
  end

  def activity_display_name
    @work_program_activity.program_name
  end

  def hours_input_t_scope
    "activities.work_programs.hours_input"
  end

  def hours_input_completed_path
    if params[:from_review].present?
      review_activities_flow_work_program_path(id: @work_program_activity, from_edit: params[:from_edit].presence)
    else
      new_activities_flow_work_program_document_upload_path(work_program_id: @work_program_activity.id, from_edit: params[:from_edit].presence)
    end
  end
end
