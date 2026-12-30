require "rails_helper"

RSpec.describe CbvInvitationService, type: :service do
  let(:event_logger) { instance_double(GenericEventTracker) }
  let(:service) { described_class.new(event_logger) }
  let(:cbv_flow_invitation_params) do
    attributes_for(:cbv_flow_invitation).merge(
      cbv_applicant_attributes: attributes_for(:cbv_applicant)
    )
  end
  let(:current_user) { create(:user) }

  before do
    allow(event_logger).to receive(:track)
  end

  describe '#invite' do
    context 'when delivery method is :email' do
      it 'creates an invitation with correct parameters' do
        service.invite(
          cbv_flow_invitation_params,
          current_user,
          delivery_method: :email
        )

        invitation = CbvFlowInvitation.last
        expect(invitation).to have_attributes(
          user: current_user,
          cbv_applicant: have_attributes(
            case_number: cbv_flow_invitation_params[:case_number]
          )
        )
      end

      it 'sends an email invitation' do
        expect do
          service.invite(
            cbv_flow_invitation_params,
            current_user,
            delivery_method: :email
          )
        end.to change { ActionMailer::Base.deliveries.count }
          .by(1)

        email = ActionMailer::Base.deliveries.last
        expect(email.to).to include(cbv_flow_invitation_params[:email_address])
      end

      it 'tracks the event' do
        service.invite(
          cbv_flow_invitation_params,
          current_user,
          delivery_method: :email
        )

        invitation = CbvFlowInvitation.last
        expect(event_logger).to have_received(:track).with(
          'CaseworkerInvitedApplicantToFlow',
          nil,
          hash_including(invitation_id: invitation.id)
        )
      end
    end

    context 'when delivery method is nil' do
      it 'creates an invitation with correct parameters' do
        service.invite(
          cbv_flow_invitation_params,
          current_user,
          delivery_method: nil
        )

        invitation = CbvFlowInvitation.last
        expect(invitation).to have_attributes(
          user: current_user,
          cbv_applicant: have_attributes(
            case_number: cbv_flow_invitation_params[:case_number]
          )
        )
      end

      it 'logs a message instead of sending an email' do
        allow(Rails.logger).to receive(:info)

        expect do
          service.invite(
            cbv_flow_invitation_params,
            current_user,
            delivery_method: nil
          )
        end.not_to change { ActionMailer::Base.deliveries.count }


        expect(Rails.logger).to have_received(:info).with(/Generated invitation ID:/)
      end

      it 'tracks the event' do
        service.invite(
          cbv_flow_invitation_params,
          current_user,
          delivery_method: nil
        )

        invitation = CbvFlowInvitation.last
        expect(event_logger).to have_received(:track).with(
          'CaseworkerInvitedApplicantToFlow',
          nil,
          hash_including(invitation_id: invitation.id)
        )
      end
    end

    context "test_persona event property" do
      before do
        allow(Rails.application.config).to receive(:is_internal_environment).and_return(true)
      end

      it "is nil for an ordinary applicant" do
        service.invite(cbv_flow_invitation_params, current_user, delivery_method: nil)

        expect(event_logger).to have_received(:track).with(
          'CaseworkerInvitedApplicantToFlow', nil, hash_including(test_persona: nil)
        )
      end

      it "is the persona key when the applicant's name triggers a persona" do
        cbv_flow_invitation_params[:cbv_applicant_attributes].merge!(first_name: "W2Daily", last_name: "Persona")

        service.invite(cbv_flow_invitation_params, current_user, delivery_method: nil)

        expect(event_logger).to have_received(:track).with(
          'CaseworkerInvitedApplicantToFlow', nil, hash_including(test_persona: "w2_daily")
        )
      end

      it "is nil outside internal environments" do
        allow(Rails.application.config).to receive(:is_internal_environment).and_return(false)
        cbv_flow_invitation_params[:cbv_applicant_attributes].merge!(first_name: "W2Daily", last_name: "Persona")

        service.invite(cbv_flow_invitation_params, current_user, delivery_method: nil)

        expect(event_logger).to have_received(:track).with(
          'CaseworkerInvitedApplicantToFlow', nil, hash_including(test_persona: nil)
        )
      end
    end
  end

  describe "#invite_to_activity_flow" do
    let(:cbv_flow_invitation) { create(:cbv_flow_invitation) }

    it "persists employment_focused: true when passed" do
      invitation = service.invite_to_activity_flow(cbv_flow_invitation, employment_focused: true)

      expect(invitation).to be_persisted
      expect(invitation.employment_focused).to be(true)
    end

    it "persists unpaid_work_only when requested" do
      invitation = service.invite_to_activity_flow(cbv_flow_invitation, unpaid_work_only: true)

      expect(invitation).to be_persisted
      expect(invitation).to be_unpaid_work_only
    end

    it "defaults unpaid_work_only to false" do
      invitation = service.invite_to_activity_flow(cbv_flow_invitation)

      expect(invitation).not_to be_unpaid_work_only
    end

    it "defaults employment_focused to false" do
      invitation = service.invite_to_activity_flow(cbv_flow_invitation)

      expect(invitation.employment_focused).to be(false)
    end

    it "attaches no persona to an ordinary invitation" do
      allow(Rails.application.config).to receive(:is_internal_environment).and_return(true)

      invitation = service.invite_to_activity_flow(cbv_flow_invitation)

      expect(invitation.test_persona).to be_nil
      expect(invitation.test_persona_mode).to be_nil
    end

    context "with a test persona name" do
      let(:cbv_flow_invitation) do
        create(:cbv_flow_invitation, :la_ldh,
               cbv_applicant: build(:cbv_applicant, :la_ldh, first_name: "W2Daily", last_name: "Persona"))
      end

      before do
        allow(Rails.application.config).to receive(:is_internal_environment).and_return(true)
      end

      it "attaches the persona in hub_data_preloaded mode" do
        invitation = service.invite_to_activity_flow(cbv_flow_invitation)

        expect(invitation).to be_persisted
        expect(invitation.reload.test_persona).to eq("w2_daily")
        expect(invitation).to be_test_persona_mode_hub_data_preloaded
      end

      it "logs the persona key and invitation id without the applicant's name" do
        allow(Rails.logger).to receive(:info)

        invitation = service.invite_to_activity_flow(cbv_flow_invitation)

        expect(Rails.logger).to have_received(:info)
          .with("Attached test persona w2_daily to activity flow invitation #{invitation.id}")
      end

      it "leaves an ordinary invitation outside internal environments" do
        allow(Rails.application.config).to receive(:is_internal_environment).and_return(false)

        invitation = service.invite_to_activity_flow(cbv_flow_invitation)

        expect(invitation).to be_persisted
        expect(invitation.test_persona).to be_nil
        expect(invitation.test_persona_mode).to be_nil
      end
    end

    context "when the applicant has no names" do
      # Some agencies' v2 contracts don't require names; skip the applicant
      # validations to get there.
      let(:cbv_flow_invitation) do
        create(:cbv_flow_invitation).tap do |invitation|
          invitation.cbv_applicant.update_columns(first_name: nil, last_name: nil)
        end
      end

      it "leaves an ordinary invitation" do
        allow(Rails.application.config).to receive(:is_internal_environment).and_return(true)

        invitation = service.invite_to_activity_flow(cbv_flow_invitation)

        expect(invitation).to be_persisted
        expect(invitation.test_persona).to be_nil
      end
    end
  end
end
