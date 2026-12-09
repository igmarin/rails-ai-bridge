# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'RailsAiBridge.deprecator' do
  subject(:deprecator) { RailsAiBridge.deprecator }

  it 'is an ActiveSupport::Deprecation for the gem' do
    expect(deprecator).to be_a(ActiveSupport::Deprecation)
    expect(deprecator.gem_name).to eq('rails-ai-bridge')
  end

  it 'targets removal in 6.0' do
    expect(deprecator.deprecation_horizon).to eq('6.0')
  end

  it 'is memoized' do
    expect(RailsAiBridge.deprecator).to be(deprecator)
  end

  describe "'rails_ai_bridge.deprecator' engine initializer" do
    let(:initializer) do
      RailsAiBridge::Engine.initializers.find { |init| init.name == 'rails_ai_bridge.deprecator' }
    end

    it 'runs before environment config so host deprecation settings apply' do
      expect(initializer.before).to eq(:load_environment_config)
    end

    it 'registers the deprecator on app.deprecators' do
      deprecators = ActiveSupport::Deprecation::Deprecators.new
      initializer.run(double('app', deprecators: deprecators))

      expect(deprecators[:rails_ai_bridge]).to be(deprecator)
    end

    it 'skips registration when the app has no deprecators API' do
      expect { initializer.run(Object.new) }.not_to raise_error
    end
  end
end
