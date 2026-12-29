require "rails_helper"

RSpec.describe ArgyleServiceResolver do
  let(:persona_invitation) { create(:activity_flow_invitation, :with_test_persona, test_persona: "w2_weekly") }

  def identity_name(service, account)
    service.fetch_identities_api(account: account)["results"].sole["full_name"]
  end

  it "gives a persona flow persona data for its persona accounts" do
    flow = create(:activity_flow, activity_flow_invitation: persona_invitation)

    expect(identity_name(described_class.for(flow), "persona-w2_weekly-0")).to eq("W2Weekly Persona")
  end

  it "gives a flow without a persona the real Argyle service for its agency" do
    flow = create(:activity_flow, activity_flow_invitation: create(:activity_flow_invitation))

    service = described_class.for(flow)

    expect(service).to be_an_instance_of(Aggregators::Sdk::ArgyleService)
    expect(service.build_url("accounts")).to start_with("https://api-sandbox.argyle.com/")
  end

  it "gives an income flow the real Argyle service" do
    expect(described_class.for(create(:cbv_flow))).to be_an_instance_of(Aggregators::Sdk::ArgyleService)
  end

  it "gives the real Argyle service outside an internal environment, even for a persona invitation" do
    flow = create(:activity_flow, activity_flow_invitation: persona_invitation)
    allow(Rails.application.config).to receive(:is_internal_environment).and_return(false)

    expect(described_class.for(flow)).to be_an_instance_of(Aggregators::Sdk::ArgyleService)
  end
end
