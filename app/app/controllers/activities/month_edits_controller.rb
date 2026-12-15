class Activities::MonthEditsController < Activities::BaseController
  ACTIVITY_ASSOCIATIONS = {
    "community_service" => :volunteering_activities,
    "work_programs" => :work_program_activities,
    "employment" => :employment_activities
  }.freeze

  def destroy
    association = ACTIVITY_ASSOCIATIONS[params[:activity_type]]
    raise ActiveRecord::RecordNotFound unless association

    activity = @flow.public_send(association).find(params[:activity_id])
    activity.with_lock { activity.discard_month_edit! }
    redirect_to activities_flow_root_path, status: :see_other
  end
end
