# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Doctor::Checkers::IntrospectionWarningsChecker do
  subject(:result) { described_class.new(app).call }

  let(:app) { Rails.application }

  it 'passes when the context has no warnings' do
    allow(RailsAiBridge::ContextProvider).to receive(:fetch).with(app).and_return({ app_name: 'Demo' })

    expect(result).to have_attributes(name: 'Introspection warnings', status: :pass, fix: nil)
  end

  it 'warns with every context[:warnings] entry' do
    warnings = ['models: eager load failed: LoadError: x', 'controllers: eager load failed: LoadError: x']
    allow(RailsAiBridge::ContextProvider).to receive(:fetch).with(app).and_return({ warnings: warnings })

    expect(result.status).to eq(:warn)
    expect(result.message).to eq(warnings.join('; '))
    expect(result.fix).to include('zeitwerk:check')
  end

  it 'warns without raising when introspection itself fails' do
    allow(RailsAiBridge::ContextProvider).to receive(:fetch).and_raise(StandardError, 'boom')

    expect(result).to have_attributes(status: :warn, message: 'Introspection failed: boom')
  end
end
