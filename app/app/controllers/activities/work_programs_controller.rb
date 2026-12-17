# Query params used for navigation context:
#
#   from_edit   — "User entered from the hub's Edit button." Set only by the
#                 hub edit link. Threads through the flow so the review page
#                 shows "Save changes" and hides the back button.
#
#   from_review — "User clicked Edit on the review page to fix one thing."
#                 Set by edit links on the review page. Tells controllers to
#                 redirect back to review instead of advancing forward.
class Activities::WorkProgramsController < Activities::BaseController
  include NavigationTracking

  before_action :set_work_program_activity, only: %i[edit update destroy review save_review]
  before_action :ensure_review_ready, only: :review
  before_action :set_back_url, only: %i[edit review]

  after_action :track_info_viewed_event, only: %i[new edit]
  after_action :track_review_viewed_event, only: :review

  def new
    @work_program_activity = @flow.work_program_activities.new
  end

  def create
    @work_program_activity = @flow.work_program_activities.new(
      work_program_activity_params.merge(draft: true, selected_months: @flow.tokenized? ? [] : nil)
    )
    if @work_program_activity.save
      track_info_submission
      redirect_to month_entry_path
    else
      track_info_validation_failed
      render :new, status: :unprocessable_content
    end
  end

  def update
    if @work_program_activity.update(work_program_activity_params)
      track_info_submission
      if params[:from_review].present?
        redirect_to review_activities_flow_work_program_path(id: @work_program_activity, from_edit: params[:from_edit].presence)
      else
        redirect_to month_entry_path
      end
    else
      track_info_validation_failed
      render :edit, status: :unprocessable_content
    end
  end

  def review
  end

  def save_review
    return unless save_activity_review(@work_program_activity, activity_type: :work_programs) { review_params }

    track_event(TrackEvent::WorkProgramReviewSubmitted, work_program_activity_id: @work_program_activity.id)
    redirect_to after_activity_path
  end

  def destroy
    @work_program_activity.destroy

    redirect_to activities_flow_root_path
  end

  private

  def ensure_review_ready
    return unless @work_program_activity.uses_selected_month_hours?
    return redirect_to month_entry_path if @work_program_activity.editable_months.empty?

    month_index = if @work_program_activity.month_edit_revision
                    @work_program_activity.incomplete_month_edit_index
                  else
                    @work_program_activity.first_unreported_month_index
                  end
    redirect_to month_hours_path(month_index) if month_index
  end

  def month_entry_path
    if @work_program_activity.requires_month_selection?
      edit_activities_flow_work_program_month_selection_path(work_program_id: @work_program_activity, from_edit: params[:from_edit].presence)
    else
      month_hours_path(0)
    end
  end

  def month_hours_path(month_index)
    edit_activities_flow_work_program_month_path(work_program_id: @work_program_activity, id: month_index, from_edit: params[:from_edit].presence)
  end

  def track_info_viewed_event
    return unless response.successful?

    track_event(TrackEvent::WorkProgramInfoViewed, work_program_activity_id: @work_program_activity&.id)
  end

  def track_review_viewed_event
    return unless response.successful?

    track_event(TrackEvent::WorkProgramReviewViewed, work_program_activity_id: @work_program_activity.id)
  end

  def track_info_submission
    track_event(TrackEvent::WorkProgramInfoSubmitted, work_program_activity_id: @work_program_activity.id)
  end

  def track_info_validation_failed
    track_event(
      TrackEvent::WorkProgramInfoValidationFailed,
      work_program_activity_id: @work_program_activity.id,
      error_fields: @work_program_activity.errors.attribute_names.map(&:to_s)
    )
  end

  def set_back_url
    if action_name == "edit" && params[:from_review].present?
      @back_url = review_activities_flow_work_program_path(
        id: @work_program_activity,
        from_edit: params[:from_edit].presence
      )
    elsif action_name == "review" && params[:from_edit].blank?
      @back_url = new_activities_flow_work_program_document_upload_path(
        work_program_id: @work_program_activity
      )
    end
  end

  def set_work_program_activity
    @work_program_activity = @flow.work_program_activities.find(params[:id])
  end

  def review_params
    work_program_form_params.permit(:additional_comments)
  end

  def work_program_activity_params
    work_program_form_params.permit(*WorkProgramActivity::FIELDS)
  end

  def work_program_form_params
    params.require(request.path_parameters.fetch(:work_program_form_key, :work_program_activity))
  end
end
