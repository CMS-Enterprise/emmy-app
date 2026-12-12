require 'rails_helper'

RSpec.describe ExampleFeatureService do
  describe '.call' do
    let(:actor) { double('Actor', flipper_id: 'user_123') }

    context 'when :new_feature_flag is enabled for everyone' do
      before do
        Flipper.enable(:new_feature_flag)
      end

      it 'returns Option A' do
        expect(described_class.call(actor)).to eq("Option A: The new feature is enabled!")
      end
    end

    context 'when :new_feature_flag is disabled for everyone' do
      before do
        Flipper.disable(:new_feature_flag)
      end

      it 'returns Option B' do
        expect(described_class.call(actor)).to eq("Option B: The old behavior is still here.")
      end
    end

    context 'when :new_feature_flag is enabled for a percentage of actors' do
      before do
        Flipper.disable(:new_feature_flag)
        Flipper.enable_percentage_of_actors(:new_feature_flag, 50)
      end

      it 'returns different options based on the actor' do
        # We find two actors that fall on different sides of the 50% threshold
        # Flipper uses Zlib.crc32(feature_name.to_s + actor.flipper_id.to_s) % 100

        actor_a = double('ActorA', flipper_id: 'actor_1') # This one might be enabled
        actor_b = double('ActorB', flipper_id: 'actor_2') # This one might be disabled

        # Instead of guessing IDs, we can just check if they are different for a set of actors
        results = (1..10).map do |i|
          described_class.call(double("Actor_#{i}", flipper_id: i.to_s))
        end

        expect(results).to include("Option A: The new feature is enabled!")
        expect(results).to include("Option B: The old behavior is still here.")
      end
    end
  end
end
