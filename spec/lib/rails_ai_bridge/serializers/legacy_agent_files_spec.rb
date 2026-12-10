# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Serializers::LegacyAgentFiles do
  before { allow(RailsAiBridge.deprecator).to receive(:warn) }

  describe 'names kept from 5.5.0, deprecated' do
    it 'resolves WARNING to the current notice and warns' do
      expect(described_class::WARNING).to eq(RailsAiBridge::Config::Deprecations::LEGACY_AGENT_FILES)
      expect(RailsAiBridge.deprecator).to have_received(:warn)
        .with(/LegacyAgentFiles::WARNING is deprecated!/, anything)
    end

    it 'resolves WARN_MUTEX to a Mutex and warns' do
      expect(described_class::WARN_MUTEX).to be_a(Mutex)
      expect(RailsAiBridge.deprecator).to have_received(:warn)
        .with(/LegacyAgentFiles::WARN_MUTEX is deprecated and unused/, anything)
    end

    it 'keeps .warn_once as a no-op that warns' do
      expect(described_class.warn_once(%i[cursor])).to be_nil
      expect(RailsAiBridge.deprecator).to have_received(:warn).with(/warn_once is deprecated and does nothing/)
    end

    it 'keeps .reset_warning! as a no-op that warns' do
      expect(described_class.reset_warning!).to be_nil
      expect(RailsAiBridge.deprecator).to have_received(:warn).with(/reset_warning! is deprecated and does nothing/)
    end
  end
end
