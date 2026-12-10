# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Doctor::Checkers::StimulusMcpToolChecker do
  let(:app) { Rails.application }
  let(:checker) { described_class.new(app) }

  describe '#call' do
    before do
      allow(checker).to receive(:stimulus_files_present?).and_return(true)
      allow(RailsAiBridge.configuration.introspectors).to receive(:include?).with(:stimulus).and_return(true)
    end

    context 'when stimulus tool is registered' do
      it 'returns a pass check' do
        allow(checker).to receive(:tool_registered?).with('rails_get_stimulus').and_return(true)
        result = checker.call
        expect(result.status).to eq(:pass)
        expect(result.message).to include('available for Hotwire UI inspection')
      end
    end

    context 'when stimulus tool is not registered' do
      it 'returns a fail check' do
        allow(checker).to receive(:tool_registered?).with('rails_get_stimulus').and_return(false)
        result = checker.call
        expect(result.status).to eq(:fail)
        expect(result.message).to include('is not registered')
      end
    end

    context 'when rails_get_stimulus is in excluded_tools (#419)' do
      it 'returns a fail check' do
        allow(RailsAiBridge.configuration).to receive(:excluded_tools).and_return(['rails_get_stimulus'])
        expect(checker.call).to have_attributes(status: :fail, fix: include('Remove `rails_get_stimulus` from `config.excluded_tools`'))
      end

      it 'passes when an additional tool supplies the same name' do
        allow(RailsAiBridge.configuration).to receive_messages(excluded_tools: ['rails_get_stimulus'],
                                                               additional_tools: [RailsAiBridge::Tools::GetStimulus])
        expect(checker.call.status).to eq(:pass)
      end
    end

    context 'when excluded_tools names an unknown tool' do
      it 'returns a fail check instead of raising' do
        allow(RailsAiBridge.configuration).to receive(:excluded_tools).and_return(['rails_no_such_tool'])
        result = checker.call
        expect(result.status).to eq(:fail)
        expect(result.message).to include('MCP tool list could not be built', 'rails_no_such_tool')
      end
    end

    context 'when stimulus files are not present' do
      it 'returns a pass check and skips further checks' do
        allow(checker).to receive(:stimulus_files_present?).and_return(false)
        result = checker.call
        expect(result.status).to eq(:pass)
        expect(result.message).to include('stimulus MCP tool not required')
      end
    end

    context 'when stimulus introspector is disabled' do
      it 'returns a warn check' do
        allow(RailsAiBridge.configuration.introspectors).to receive(:include?).with(:stimulus).and_return(false)
        result = checker.call
        expect(result.status).to eq(:warn)
        expect(result.message).to include('introspector is disabled')
      end
    end
  end
end
