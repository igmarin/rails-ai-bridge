# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::SafeLogger do
  describe '.warn' do
    it 'writes to Rails.logger' do
      allow(Rails.logger).to receive(:warn)
      described_class.warn('hello')
      expect(Rails.logger).to have_received(:warn).with('hello')
    end

    it 'returns nil without raising when Rails is not loaded' do
      hide_const('Rails')
      expect(described_class.warn('hello')).to be_nil
    end

    it 'returns nil without raising when the logger itself raises' do
      allow(Rails.logger).to receive(:warn).and_raise(IOError, 'log closed')
      expect(described_class.warn('hello')).to be_nil
    end

    it 'returns nil when Rails has no logger' do
      allow(Rails).to receive(:respond_to?).and_call_original
      allow(Rails).to receive(:respond_to?).with(:logger).and_return(false)
      expect(described_class.warn('hello')).to be_nil
    end
  end
end
