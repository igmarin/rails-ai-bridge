# frozen_string_literal: true

module RailsAiBridge
  module Registry
    # The one address-pinned MCP HTTP transport builder for outbound
    # context-provider calls, shared by the provider-context MCP tool and the
    # registry doctor checker. Security-relevant: this must exist in exactly
    # one place.
    module TransportFactory
      # Builds an {MCP::Client} whose HTTP connection is pinned to the first
      # policy-validated address.
      #
      # @param uri [URI] the canonical, credential-free provider URI, bound via
      #   the SDK's +url:+ keyword (required by mcp >= 1.3; positional arguments
      #   raise ArgumentError at runtime, swallowed as ConnectionError by the
      #   client boundary). Faraday applies a per-request timeout derived from
      #   +config.context_providers.timeout_seconds+ through the client's
      #   customizer block.
      # @param addresses [Array<String>] policy-validated IP addresses. The MCP
      #   SDK's +MCP::Client::HTTP+ delegates connection to Faraday; this factory
      #   installs {PinningHttpAdapter}, which connects to the approved address
      #   while preserving the original Host header and TLS SNI, so DNS rebinding
      #   cannot route the request to an unapproved address.
      # @param headers [Hash]
      # @return [MCP::Client] configured MCP client
      def self.build(uri, addresses, headers)
        providers = RailsAiBridge.configuration.context_providers
        timeout = providers.timeout_seconds.to_f
        http = MCP::Client::HTTP.new(
          url: uri,
          headers: headers,
          max_message_bytes: providers.max_response_bytes,
          max_reconnection_wait: timeout
        ) do |faraday|
          options = faraday.options
          options.timeout = timeout
          options.open_timeout = timeout
          faraday.adapter PinningHttpAdapter, addresses: addresses, original_host: uri.host
        end
        MCP::Client.new(transport: http)
      end
    end
  end
end
