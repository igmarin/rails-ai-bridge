# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Config::Deprecations do
  let(:deprecator) { RailsAiBridge.deprecator }

  before { allow(deprecator).to receive(:warn) }

  describe 'legacy_agent_files=' do
    let(:output_config) { RailsAiBridge::Config::Output.new }

    it 'warns when the option is turned on' do
      output_config.legacy_agent_files = true
      expect(deprecator).to have_received(:warn).with(described_class::LEGACY_AGENT_FILES)
    end

    it 'warns when turned on through the flat DSL' do
      RailsAiBridge::Configuration.new.legacy_agent_files = true
      expect(deprecator).to have_received(:warn).with(described_class::LEGACY_AGENT_FILES)
    end

    it 'does not warn when set to false or left at the default' do
      output_config.legacy_agent_files = false
      expect(deprecator).not_to have_received(:warn)
    end

    it 'keeps storing the value' do
      output_config.legacy_agent_files = true
      expect(output_config.legacy_agent_files).to be(true)
    end
  end

  describe 'watcher_formats=' do
    let(:output_config) { RailsAiBridge::Config::Output.new }

    it 'warns when the list names :devin' do
      output_config.watcher_formats = %i[claude devin]
      expect(deprecator).to have_received(:warn).with(described_class::DEVIN_FORMAT)
    end

    it 'warns for a string devin key' do
      output_config.watcher_formats = 'devin'
      expect(deprecator).to have_received(:warn).with(described_class::DEVIN_FORMAT)
    end

    it 'does not warn for :all or lists without devin' do
      output_config.watcher_formats = :all
      output_config.watcher_formats = %i[claude codex]
      expect(deprecator).not_to have_received(:warn)
    end
  end

  describe 'RailsAiBridge.generate_context' do
    let(:serializer) { instance_double(RailsAiBridge::Serializers::ContextFileSerializer, call: { written: [], skipped: [] }) }

    before do
      allow(RailsAiBridge).to receive(:introspect).and_return({})
      allow(RailsAiBridge::Serializers::ContextFileSerializer).to receive(:new).and_return(serializer)
      allow(RailsAiBridge::Fingerprinter).to receive(:source_fingerprint).and_return('fp')
    end

    # generate_context caches the stubbed {} context in ContextProvider; drop it for later specs.
    after { RailsAiBridge::ContextProvider.reset! }

    it 'warns when the caller asks for the :devin format by name' do
      RailsAiBridge.generate_context(Rails.application, format: :devin)
      expect(deprecator).to have_received(:warn).with(described_class::DEVIN_FORMAT)
    end

    it 'does not warn for :all, other formats, or format lists' do
      RailsAiBridge.generate_context(Rails.application)
      RailsAiBridge.generate_context(Rails.application, format: :claude)
      RailsAiBridge.generate_context(Rails.application, format: %i[claude devin])
      expect(deprecator).not_to have_received(:warn)
    end
  end
end
