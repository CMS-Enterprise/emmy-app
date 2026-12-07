require "rails_helper"

RSpec.describe WorkProgramActivityMonth, type: :model do
  it_behaves_like "an activity month model",
    parent_factory: :work_program_activity,
    month_factory: :work_program_activity_month,
    parent_association: :work_program_activity
end
