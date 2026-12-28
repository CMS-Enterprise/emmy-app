require "rails_helper"

RSpec.describe DevelopmentOverrides do
  describe "validation" do
    it "rejects a nonnumeric timeout" do
      expect(described_class.new(session_timeout_minutes: "soon")).not_to be_valid
    end

    it "rejects a fractional month count" do
      expect(described_class.new(reporting_window_months: "1.5")).not_to be_valid
    end

    it "rejects an unbounded timeout" do
      expect(described_class.new(session_timeout_minutes: 121)).not_to be_valid
    end

    it "rejects invalid reporting contexts" do
      expect(described_class.new(reporting_window: "unknown")).not_to be_valid
    end
  end

  describe "invitation expiration outside internal environments" do
    before { allow(Rails.application.config).to receive(:is_internal_environment).and_return(false) }

    it "ignores stored expiration overrides on activity invitations" do
      invitation = create(:activity_flow_invitation, development_overrides: { expire_immediately: true })
      expect(invitation.reload).not_to be_expired
    end

    it "ignores stored expiration overrides on income invitations" do
      invitation = create(:cbv_flow_invitation, development_overrides: { expire_immediately: true })
      expect(invitation.reload).not_to be_expired
    end
  end

  describe "flow creation" do
    subject(:flow) { ActivityFlow.create_from_invitation(invitation, "device") }

    let(:invitation) do
      create(:activity_flow_invitation, verification_range: "last_complete_month", development_overrides: {
        reporting_window: "renewal", reporting_window_start: "2026-05-15", renewal_required_months: 4
      })
    end


    it "uses renewal defaults and the invitation's requested start month" do
      expect(flow).to have_attributes(reporting_window_type: "renewal", reporting_window_months: 6, renewal_required_months: 4)
      expect(flow.reporting_window_range).to eq(Date.new(2026, 5, 1)..Date.new(2026, 10, 31))
    end

    context "when only the start date is overridden on an older invitation" do
      before do
        stub_client_agency_config_value(invitation.client_agency_id, "application_reporting_months", 3)
        invitation.update!(verification_range: nil, development_overrides: { reporting_window_start: "2026-05-01" })
      end

      it "anchors the full agency reporting window on the requested month" do
        expect(flow.reporting_window_months).to eq(3)
        expect(flow.reporting_window_range).to eq(Date.new(2026, 5, 1)..Date.new(2026, 7, 31))
      end
    end

    context "outside internal environments" do
      before { allow(Rails.application.config).to receive(:is_internal_environment).and_return(false) }

      it "ignores even previously stored overrides" do
        expect(flow).to have_attributes(reporting_window_type: "application", reporting_window_months: 1)
        expect(flow.created_at).to be_within(5.seconds).of(Time.current)
      end
    end
  end
end
