# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Registry::ResponseTooLargeError do
  subject(:error) { described_class.new('safe message') }

  it 'is a context provider error' do
    expect(error).to be_a(RailsAiBridge::Registry::ContextProviderError)
  end

  it 'keeps the message and sets the :response_too_large category' do
    expect(error.message).to eq('safe message')
    expect(error.category).to eq(:response_too_large)
  end
end
