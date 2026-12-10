require 'rails_helper'

RSpec.describe ExampleFeatureService do
  describe '.call' do
    let(:user_id) { 'user-123' }

    context 'when LaunchDarkly returns true' do
      before do
        # Mocking the LaunchDarkly client behavior
        allow(LaunchDarkly.client).to receive(:variation)
          .with("new-feature-flag", { key: user_id }, false)
          .and_return(true)
      end

      it 'returns Option A' do
        expect(described_class.call(user_id)).to eq("Option A: The new feature is enabled via LaunchDarkly!")
      end
    end

    context 'when LaunchDarkly returns false' do
      before do
        allow(LaunchDarkly.client).to receive(:variation)
          .with("new-feature-flag", { key: user_id }, false)
          .and_return(false)
      end

      it 'returns Option B' do
        expect(described_class.call(user_id)).to eq("Option B: The old behavior remains.")
      end
    end

    context 'demonstrating AB testing (percentage rollout)' do
      it 'could return different values for different users' do
        # In a real integration test or with LD in test mode,
        # you would configure the flag rules.
        # Here we just show how the call remains the same but the result differs.

        allow(LaunchDarkly.client).to receive(:variation).with("new-feature-flag", { key: 'user-a' }, false).and_return(true)
        allow(LaunchDarkly.client).to receive(:variation).with("new-feature-flag", { key: 'user-b' }, false).and_return(false)

        expect(described_class.call('user-a')).to include("Option A")
        expect(described_class.call('user-b')).to include("Option B")
      end
    end
  end
end
