# frozen_string_literal: true

module RailsAiBridge
  module Resources
    # Built-in static MCP resources: the URI list, the merged definitions
    # (static, context providers, host-declared) and the static read path.
    # Extended into {Resources}, so its methods run with +self == Resources+.
    module StaticResources
      # Static resource definitions for built-in MCP resources
      # Maps URIs to metadata including name, description, and context keys
      STATIC_RESOURCES = {
        'rails://bridge/meta' => {
          name: 'Bridge Metadata',
          description: 'Bridge runtime metadata including version, enabled introspectors, tools, ' \
                       'resources, and cache settings',
          mime_type: JSON_MIME_TYPE
        },
        'rails://schema' => {
          name: 'Database Schema',
          description: 'Full database schema including tables, columns, indexes, and foreign keys',
          mime_type: JSON_MIME_TYPE,
          key: :schema
        },
        'rails://routes' => {
          name: 'Application Routes',
          description: 'All routes with HTTP verbs, paths, and controller actions',
          mime_type: JSON_MIME_TYPE,
          key: :routes
        },
        'rails://conventions' => {
          name: 'Conventions & Patterns',
          description: 'Detected architecture patterns, conventions, and directory structure',
          mime_type: JSON_MIME_TYPE,
          key: :conventions
        },
        'rails://gems' => {
          name: 'Notable Gems',
          description: 'Gem dependencies categorized by function with explanations',
          mime_type: JSON_MIME_TYPE,
          key: :gems
        },
        'rails://controllers' => {
          name: 'Controllers',
          description: 'All controllers with actions, filters, strong params, and concerns',
          mime_type: JSON_MIME_TYPE,
          key: :controllers
        },
        'rails://config' => {
          name: 'Application Config',
          description: 'Application configuration including cache, sessions, middleware, and initializers',
          mime_type: JSON_MIME_TYPE,
          key: :config
        },
        'rails://tests' => {
          name: 'Test Infrastructure',
          description: 'Test framework, factories, fixtures, CI, and coverage configuration',
          mime_type: JSON_MIME_TYPE,
          key: :tests
        },
        'rails://migrations' => {
          name: 'Migrations',
          description: 'Migration history, pending migrations, and migration statistics',
          mime_type: JSON_MIME_TYPE,
          key: :migrations
        },
        'rails://engines' => {
          name: 'Mounted Engines',
          description: 'Mounted Rails engines and Rack apps with paths and descriptions',
          mime_type: JSON_MIME_TYPE,
          key: :engines
        },
        'rails://views' => {
          name: 'Views',
          description: 'View layer structure including layouts, templates, partials, helpers, and components',
          mime_type: JSON_MIME_TYPE,
          key: :views
        },
        'rails://stimulus' => {
          name: 'Stimulus Controllers',
          description: 'Stimulus controller inventory with targets, values, actions, outlets, and classes',
          mime_type: JSON_MIME_TYPE,
          key: :stimulus
        },
        'rails://semantic/analysis' => {
          name: 'Semantic Analysis',
          description: 'Rubydex-powered semantic analysis including pattern detection, ' \
                       'relationship mapping, complexity hotspots, and codebase statistics',
          mime_type: JSON_MIME_TYPE,
          key: :semantic
        }
      }.freeze

      # Returns built-in and user-defined MCP resource definitions.
      #
      # @return [Hash{String => Hash}] resource definitions keyed by URI
      def resource_definitions
        STATIC_RESOURCES
          .merge(context_provider_resources)
          .merge(RailsAiBridge.configuration.additional_resources)
      end

      # Builds the list of static +MCP::Resource+ objects for all registered URIs.
      # Intended to be passed to +MCP::Server.new(resources: ...)+ at construction time.
      #
      # @return [Array<MCP::Resource>]
      def build_resources
        resource_definitions.map do |uri, meta|
          MCP::Resource.new(
            uri: uri,
            name: meta[:name],
            description: meta[:description],
            mime_type: meta[:mime_type]
          )
        end
      end

      private

      # Resolves static resource URIs using predefined resource definitions.
      # Special case for bridge metadata, otherwise uses context sections.
      # @param uri [String] static resource URI
      # @return [Hash, nil] resource data or nil if not found
      def read_static_resource(uri)
        return bridge_metadata if uri == 'rails://bridge/meta'

        definition = resource_definitions[uri]
        return nil unless definition

        return read_context_provider(definition[:context_provider_name]) if definition[:context_provider_name]

        fetch_context_section(definition[:key])
      end

      # Generates bridge metadata including version, configuration, and available resources.
      # Combines static bridge info with dynamic context information.
      # @return [Hash] complete bridge metadata
      def bridge_metadata
        context = ContextProvider.fetch || {}

        {
          bridge_version: RailsAiBridge::VERSION,
          server_name: RailsAiBridge.configuration.server_name,
          server_version: RailsAiBridge.configuration.server_version,
          context_mode: RailsAiBridge.configuration.context_mode,
          cache_ttl: RailsAiBridge.configuration.cache_ttl,
          app_name: context[:app_name],
          generated_at: context[:generated_at],
          enabled_introspectors: RailsAiBridge.configuration.introspectors.map(&:to_s),
          available_tools: (RailsAiBridge::Server::TOOLS + RailsAiBridge.configuration.additional_tools).map(&:tool_name).sort,
          available_resources: resource_definitions.keys.sort,
          available_sections: context.keys.grep(Symbol).map(&:to_s).sort
        }
      end
    end
  end
end
