FactoryBot.define do
  factory :activity_flow_invitation do
    client_agency_id { "sandbox" }
    reference_id { nil }
    cbv_applicant { nil }

    # Attaches a test persona, as the API name trigger or the Launcher would.
    # Pick the persona with test_persona: and the mode with test_persona_mode:
    # (or the :user_connects_payroll trait).
    trait :with_test_persona do
      test_persona { "w2_weekly" }
      test_persona_mode { "hub_data_preloaded" }
    end
  end
end
