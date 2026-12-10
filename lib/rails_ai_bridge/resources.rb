# frozen_string_literal: true

require 'mcp'

module RailsAiBridge
  # Registers MCP resources and resource templates that expose
  # static introspection data AI clients can read directly.
  #
  # == Architectural role: intentional protocol facade
  #
  # Resources is still the single registration and dispatch point MCP
  # requires: Server and Doctor call only this module. The static resource
  # list lives in {StaticResources} and the URI templates in {Templates};
  # both are extended into this module, so their methods are singleton
  # methods of Resources. Reads resolve static URIs first, then templates,
  # and every payload passes through the section sanitizers defined here.
  #
  # The one edge to watch: sanitize_conventions_section reaches into
  # Serializers::ContextSummary internals; extract a shared sanitizer if
  # serializers are refactored.
  module Resources
    # Standard MIME type for all JSON resources
    JSON_MIME_TYPE = 'application/json'

    # Section-specific sanitizers applied before exposing static MCP resources.
    RESOURCE_SECTION_SANITIZERS = {
      conventions: :sanitize_conventions_section
    }.freeze

    # Error message template for unknown resources
    UNKNOWN_RESOURCE_ERROR = 'Unknown resource: %s'

    extend StaticResources
    extend Templates

    # Static resource definitions for built-in MCP resources (see {StaticResources}).
    STATIC_RESOURCES = StaticResources::STATIC_RESOURCES

    # Public on Resources before the split; +extend+ shares methods, not constants.
    MODEL_URI_PATTERN = Templates::MODEL_URI_PATTERN
    VIEW_URI_PATTERN = Templates::VIEW_URI_PATTERN
    STIMULUS_URI_PATTERN = Templates::STIMULUS_URI_PATTERN
    CONTEXT_PROVIDER_URI_PATTERN = Templates::CONTEXT_PROVIDER_URI_PATTERN
    MODEL_NOT_FOUND_ERROR = Templates::MODEL_NOT_FOUND_ERROR
    VIEW_NOT_FOUND_ERROR = Templates::VIEW_NOT_FOUND_ERROR
    STIMULUS_NOT_FOUND_ERROR = Templates::STIMULUS_NOT_FOUND_ERROR

    class << self
      # Registers the +resources/read+ handler on an already-constructed MCP server.
      # Resources and templates must be passed to +MCP::Server.new+ before calling this —
      # see {build_resources} and {build_templates}.
      #
      # @param server [MCP::Server] server instance to register the handler on
      # @return [void]
      def register(server)
        require 'json'

        server.resources_read_handler do |params|
          handle_read(params)
        end
      end

      private

      # Handles MCP resource read requests with proper error handling.
      # @param params [Hash] request parameters containing :uri
      # @return [Array<Hash>] MCP resource response
      # @raise [RuntimeError] when resource is not found
      def handle_read(params)
        uri = params[:uri]
        payload = resolve_resource_payload(uri)

        raise UNKNOWN_RESOURCE_ERROR % uri unless payload

        json_resource(uri, payload)
      end

      # Resolves the payload for a concrete MCP resource URI.
      # Attempts static resources first, then templated resources.
      # @param uri [String] resource URI requested by the client
      # @return [Object, nil] serializable payload, or +nil+ when no resolver matches
      def resolve_resource_payload(uri)
        read_static_resource(uri) || read_templated_resource(uri)
      end

      # Builds dynamic MCP resource definitions for each context provider declared
      # in the registry manifest. Each provider is exposed as a readable resource
      # at +rails://context-providers/{name}+.
      #
      # @return [Hash{String => Hash}] resource definitions keyed by URI
      def context_provider_resources
        manifest = load_registry_manifest
        return {} unless manifest

        manifest.context_providers.each_with_object({}) do |(name, provider), resources|
          uri = "rails://context-providers/#{name}"
          resources[uri] = {
            name: "Context Provider: #{name}",
            description: "Context provider '#{name}' (#{provider.type}) declared in the registry manifest",
            mime_type: JSON_MIME_TYPE,
            context_provider_name: name
          }
        end
      end

      # Loads the registry manifest from the configured path, returning nil when
      # no manifest is configured or the file is missing/unreadable.
      #
      # @return [Registry::RegistryManifest, nil]
      def load_registry_manifest
        path = RailsAiBridge.configuration.registry.registry_manifest_path
        return nil unless path && File.exist?(path)

        Registry::RegistryManifest.from_file(path)
      rescue ArgumentError => error
        Rails.logger&.error { "[rails-ai-bridge] Resource manifest load failed: #{error.message}" }
        nil
      end

      # Fetches a single context provider by name from the registry manifest.
      # @param name [String] provider name to find
      # @return [Hash, nil] provider data or nil if not found
      def read_context_provider(name)
        manifest = load_registry_manifest
        return nil unless manifest

        provider = manifest.context_providers[name]
        return nil unless provider

        {
          name: name,
          type: provider.type,
          endpoint: provider.endpoint,
          optional: provider.optional?,
          tools: provider.tools.map do |tool|
            spec = { name: tool.name }
            spec[:field] = tool.field if tool.mapped?
            spec[:arguments] = tool.arguments if tool.arguments
            spec
          end
        }
      end

      # Safely extracts a value from context with fallback.
      # Provides consistent error handling for missing context sections.
      # @param key [Symbol] context section key
      # @return [Hash] context data or empty hash
      def fetch_context_section(key)
        sanitize_context_section(key, ContextProvider.fetch_section(key) || {})
      end

      # Applies resource-specific sanitizers before returning static MCP resource data.
      #
      # @param key [Symbol] context section key being exposed as an MCP resource
      # @param section [Hash] raw context section
      # @return [Hash] sanitized context section
      def sanitize_context_section(key, section)
        sanitizer = RESOURCE_SECTION_SANITIZERS[key]
        return section unless sanitizer

        send(sanitizer, section)
      end

      # Filters secret-bearing config paths from the conventions MCP resource.
      #
      # @param section [Hash] raw +:conventions+ context section
      # @return [Hash] conventions section with safe +:config_files+ entries
      def sanitize_conventions_section(section)
        config_files = section[:config_files] if section.is_a?(Hash)
        return section unless config_files

        section.merge(config_files: Serializers::ContextSummary.safe_config_files(config_files))
      end

      # Formats a JSON MCP resource response payload for the requested URI.
      # Converts any serializable payload to pretty-printed JSON.
      # @param uri [String] resource URI being served
      # @param payload [Object] serializable content returned to the client
      # @return [Array<Hash>] MCP resource response rows
      def json_resource(uri, payload)
        content = JSON.pretty_generate(payload)
        [{ uri: uri, mime_type: JSON_MIME_TYPE, text: content }]
      end
    end
  end
end
