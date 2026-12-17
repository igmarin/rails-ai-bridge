# frozen_string_literal: true

require 'spec_helper'
require 'faraday'

RSpec.describe RailsAiBridge::Registry::TransportFactory do
  let(:config) do
    RailsAiBridge::Config::ContextProviders.new.tap do |providers|
      providers.timeout_seconds = 5
    end
  end
  let(:canonical_uri) { URI.parse('https://example.com/mcp') }
  let(:client) { described_class.build(canonical_uri, ['192.0.2.1'], {}) }
  let(:transport) { client.transport }

  before do
    allow(RailsAiBridge).to receive(:configuration).and_return(
      instance_double(RailsAiBridge::Configuration, context_providers: config)
    )
  end

  after do
    transport.close
  rescue StandardError
    nil
  end

  describe '.build' do
    it 'builds an MCP client wrapping an HTTP transport bound to the canonical URL' do
      expect(client).to be_a(MCP::Client)
      expect(transport).to be_a(MCP::Client::HTTP)
      expect(transport.url.to_s).to eq('https://example.com/mcp')
    end

    it 'applies the configured timeout to the underlying Faraday connection' do
      config.timeout_seconds = 7

      customizer = transport.instance_variable_get(:@faraday_customizer)
      connection = Faraday.new
      customizer.call(connection)

      expect(connection.options.timeout).to eq(7)
      expect(connection.options.open_timeout).to eq(7)
    end

    it 'binds max_message_bytes to the configured max_response_bytes' do
      config.max_response_bytes = 2_097_152

      expect(transport.instance_variable_get(:@max_message_bytes)).to eq(2_097_152)
    end
  end
end
