# frozen_string_literal: true

module RailsAiBridge
  module Config
    # Holds MCP server transport and extensibility settings.
    class Server
      # @return [String] MCP server name advertised to clients
      attr_accessor :server_name

      # @return [String] MCP server version advertised to clients
      attr_accessor :server_version

      # @return [String] HTTP path for the MCP endpoint
      attr_accessor :http_path

      # @return [String] bind address for the standalone HTTP transport
      attr_accessor :http_bind

      # @return [Integer] port for the standalone HTTP transport
      attr_accessor :http_port

      # @return [Boolean] auto-mount MCP HTTP endpoint via Rack middleware
      attr_accessor :auto_mount

      # @return [Boolean] register the data-access tools (rails_query, rails_read_logs).
      #   Disabled by default: these tools reach live application data (database rows,
      #   log files) and bypass MCP introspection exclusions, so hosts must opt in.
      # :reek:Attribute -- configuration requires a public writer for initializer setup.
      attr_accessor :enable_data_tools

      # @return [Array<Class>] additional MCP tool classes appended to the built-in list
      attr_accessor :additional_tools

      # @return [Hash{String => Hash}] additional MCP resources merged with built-in resources
      attr_accessor :additional_resources

      # @return [Array<String, Symbol>] built-in MCP tool names (e.g. +"rails_get_view"+) that are
      #   not registered with the MCP server. Defaults to +[]+ (every tool registered). Unknown names
      #   raise {RailsAiBridge::ConfigurationError} with a suggestion when the server is built.
      # :reek:Attribute -- configuration requires a public writer for initializer setup.
      attr_accessor :excluded_tools

      # @return [Boolean] when +true+, MCP tool answers end with one short static hint naming a
      #   useful next tool call (see {RailsAiBridge::Tools::NextCallHints}). Defaults to +false+.
      # :reek:Attribute -- configuration requires a public writer for initializer setup.
      attr_accessor :next_call_hints

      def initialize
        @server_name        = 'rails-ai-bridge'
        @server_version     = RailsAiBridge::VERSION
        @http_path          = '/mcp'
        @http_bind          = '127.0.0.1'
        @http_port          = 6029
        @auto_mount         = false
        @enable_data_tools  = false
        @additional_tools   = []
        @additional_resources = {}
        @excluded_tools     = []
        @next_call_hints    = false
      end
    end
  end
end
