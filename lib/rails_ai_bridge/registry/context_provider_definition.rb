# frozen_string_literal: true

module RailsAiBridge
  module Registry
    # Immutable value object describing a context provider service declared in the
    # registry manifest.
    #
    # Context providers are external services (currently MCP servers) that the
    # bridge can query for project context. This definition is preparatory — the
    # data structures mirror the Rust runtime's manifest format, but no
    # integration consumes them yet.
    #
    # @!attribute [r] type
    #   @return [String] provider type, e.g. "mcp"
    # @!attribute [r] endpoint
    #   @return [String] provider HTTP endpoint base URL
    # @!attribute [r] optional
    #   @return [Boolean] whether the provider may be skipped when unavailable
    # @!attribute [r] tools
    #   @return [Array<ContextToolSpec>] tools requested from the provider
    ContextProviderDefinition = Data.define(:type, :endpoint, :optional, :tools) do
      # Builds a {ContextProviderDefinition} from a parsed JSON hash.
      #
      # @param hash [Hash] parsed JSON object
      # @return [ContextProviderDefinition]
      # @raise [ArgumentError] when a required field is missing, or the value or its tools have the wrong shape
      def self.from_json(hash)
        raise ArgumentError, "Context provider definition must be a JSON object, got #{hash.class.name}" unless hash.is_a?(Hash)

        new(
          type: hash.fetch('type'),
          endpoint: hash.fetch('endpoint'),
          optional: hash.fetch('optional', false),
          tools: parse_tools(hash['tools'] || [])
        )
      rescue KeyError => error
        raise ArgumentError, "Context provider definition missing required field: #{error.key}"
      end

      # @api private
      def self.parse_tools(tools)
        # Enumerable, not Array: an empty object has always loaded as "no tools".
        raise ArgumentError, "Context provider 'tools' must be an Array, got #{tools.class.name}" unless tools.is_a?(Enumerable)

        tools.map { |tool| ContextToolSpec.from_json(tool) }
      end

      private_class_method :parse_tools

      # @return [Boolean]
      def optional? = optional
    end
  end
end
