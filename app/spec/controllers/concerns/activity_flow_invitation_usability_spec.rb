require "rails_helper"

RSpec.describe ActivityFlowInvitationUsability do
  let(:usability_test_class) { Class.new { include ActivityFlowInvitationUsability } }
  let(:instance) { usability_test_class.new }
  let(:allow_reuse) { false }
  let(:client_agency) do
    instance_double(ClientAgencyConfig::ClientAgency, allow_activity_invitation_reuse: allow_reuse)
  end

  before do
    allow(Rails.application.config.client_agencies).to receive(:[]).with("sandbox").and_return(client_agency)
  end

  def invitation(expired:, used:)
    instance_double(ActivityFlowInvitation, client_agency_id: "sandbox", expired?: expired, used?: used)
  end

  describe "#activity_flow_invitation_unusable?" do
    it "is false when there is no invitation" do
      expect(instance.activity_flow_invitation_unusable?(nil)).to be(false)
    end

    it "is false for a fresh, unused invitation" do
      expect(instance.activity_flow_invitation_unusable?(invitation(expired: false, used: false))).to be(false)
    end

    it "is true when the invitation has expired" do
      expect(instance.activity_flow_invitation_unusable?(invitation(expired: true, used: false))).to be(true)
    end

    it "is true when the invitation has been used and the agency disallows reused" do
      expect(instance.activity_flow_invitation_unusable?(invitation(expired: false, used: true))).to be(true)
    end

    context "when the agency allows invitation reuse" do
      let(:allow_reuse) { true }

      it "is false event though the invitation has been used" do
        expect(instance.activity_flow_invitation_unusable?(invitation(expired: false, used: true))).to be(false)
      end
    end
  end
end
