FactoryBot.define do
  factory :work_program_activity do
    activity_flow { association(:activity_flow,
                                volunteering_activities_count: 0,
                                work_program_activities_count: 0,
                                education_activities_count: 0) }
    organization_name { "Goodwill" }
    program_name { "Resume Workshop" }
    street_address { "123 Main St" }
    city { "Baton Rouge" }
    state { "LA" }
    zip_code { "70802" }
    contact_name { "Casey Doe" }
    contact_email { "casey@example.com" }

    transient do
      date { activity_flow.reporting_window_range.end }
      hours { nil }
    end

    after(:create) do |activity, evaluator|
      next if evaluator.hours.nil?

      create(:work_program_activity_month,
        work_program_activity: activity,
        month: evaluator.date.beginning_of_month,
        hours: evaluator.hours)
    end
  end
end
