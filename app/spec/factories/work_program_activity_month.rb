FactoryBot.define do
  factory :work_program_activity_month do
    work_program_activity
    month { work_program_activity.activity_flow.reporting_window_range.begin.beginning_of_month }
    hours { 0 }
  end
end
