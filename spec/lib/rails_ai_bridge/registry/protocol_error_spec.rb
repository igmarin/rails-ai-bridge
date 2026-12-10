# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Registry::ProtocolError do
  subject(:error) { described_class.new('safe message') }

  it 'is a context provider error' do
    expect(error).to be_a(RailsAiBridge::Registry::ContextProviderError)
  end

  it 'keeps the message and sets the :protocol category' do
    expect(error.message).to eq('safe message')
    expect(error.category).to eq(:protocol)
  end
end
