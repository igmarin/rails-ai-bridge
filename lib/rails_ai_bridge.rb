# frozen_string_literal: true

require 'active_support'
# Standalone use (outside a Rails boot) needs Class#delegate from
# ActiveSupport; load only that extension to avoid polluting host namespaces.
require 'active_support/core_ext/module/delegation'
require 'zeitwerk'

loader = Zeitwerk::Loader.for_gem(warn_on_extra_files: false)
loader.inflector.inflect('devops_introspector' => 'DevOpsIntrospector')
loader.ignore("#{__dir__}/generators")
loader.ignore("#{__dir__}/rails-ai-bridge.rb")
loader.setup

# Require registry module for configuration
require_relative 'rails_ai_bridge/registry'

module RailsAiBridge
  class Error < StandardError; end
  class ConfigurationError < Error; end
  class IntrospectionError < Error; end

  class << self
    # Global configuration
    attr_writer :configuration

    # Returns the mutable gem configuration object.
    #
    # @return [RailsAiBridge::Configuration] current configuration instance
    def configuration
      @configuration ||= Configuration.new
    end

    # Deprecator for options and APIs scheduled for removal in 6.0.
    #
    # The engine registers it as +Rails.application.deprecators[:rails_ai_bridge]+, so the
    # host's +config.active_support.deprecation+ setting (log, raise, silence) applies to it.
    #
    # @return [ActiveSupport::Deprecation]
    def deprecator
      @deprecator ||= ActiveSupport::Deprecation.new('6.0', 'rails-ai-bridge')
    end

    # Yields the global configuration for mutation.
    #
    # @yieldparam configuration [RailsAiBridge::Configuration] mutable config object
    # @return [void]
    def configure
      yield(configuration)
    end

    # Quick access to introspect the current Rails app
    # Returns a hash of all discovered context.
    #
    # @param app [Rails::Application, nil] app to introspect, defaults to Rails.application
    # @param only [Array<Symbol>, nil] optional subset of introspector keys to run
    # @return [Hash] introspection payload with enabled sections
    def introspect(app = nil, only: nil)
      app ||= AppScope.current_app
      Introspector.new(app).call(only: only)
    end

    # Generate context files (CLAUDE.md, AGENTS.md, GEMINI.md, etc.)
    #
    # @param app [Rails::Application, nil] app to introspect, defaults to Rails.application
    # @param options [Hash] keyword options
    # @option options [Symbol, Array<Symbol>] :format output format(s); defaults to +:all+
    # @option options [Boolean] :split_rules whether to generate per-assistant rule directories; defaults to +true+
    # @option options [:overwrite, :skip, :prompt, #call] :on_conflict behaviour when a file exists with
    #   different content. +:overwrite+ (default) silently replaces; +:skip+ keeps the existing file;
    #   +:prompt+ asks via stdin; any callable receives the filepath and returns truthy to overwrite.
    # @option options [Boolean] :managed_region confine generated output to a marked region in each
    #   markdown provider file so hand-authored content survives; defaults to +config.output.managed_region+
    # @return [Hash{Symbol => Array<String>}] files grouped under +:written+ and +:skipped+
    # @raise [ArgumentError] when an unknown option key is passed
    def generate_context(app = nil, **options)
      validate_generate_context_options!(options)

      app ||= AppScope.current_app
      AppScope.with_app(app) do
        # Recompute the fingerprint now (not within the snapshot TTL) so a
        # watcher-triggered rerun sees the change; reuse the cached context
        # only when nothing changed. The cache is in-memory, per process.
        Fingerprinter::CachedSnapshot.invalidate!(app)
        build_context_serializer(ContextProvider.fetch(app), options).call
      end
    end

    # Start the MCP server programmatically
    #
    # @param app [Rails::Application, nil] app to serve, defaults to {AppScope.current_app}
    # @param transport [Symbol] transport type (:stdio or :http)
    # @return [void]
    # @raise [RailsAiBridge::ConfigurationError] when HTTP transport is unsafe in production
    def start_mcp_server(app = nil, transport: :stdio)
      app ||= AppScope.current_app
      AppScope.with_app(app) do
        Server.new(app, transport: transport).start
      end
    end

    # Raises {ConfigurationError} if +auto_mount+ is enabled in production without explicit opt-in and token.
    #
    # @return [void]
    # @raise [RailsAiBridge::ConfigurationError] when production auto-mount safety requirements are not met
    def validate_auto_mount_configuration!
      cfg = configuration
      return unless cfg.auto_mount
      return unless Rails.env.production? || cfg.mcp.require_auth_in_production

      unless cfg.allow_auto_mount_in_production
        raise ConfigurationError,
              'rails_ai_bridge: auto_mount is disabled in production unless you set allow_auto_mount_in_production = true'
      end

      return if Mcp::Authenticator.any_configured?

      raise ConfigurationError,
            'rails_ai_bridge: auto_mount in production requires an auth mechanism ' \
            "(http_mcp_token, mcp_token_resolver, mcp_jwt_decoder, or ENV['#{Mcp::Authenticator::TOKEN_ENV_KEY}'])"
    end

    private

    # Raises on unknown option keys and emits the :devin deprecation notice.
    def validate_generate_context_options!(options)
      Config::Deprecations.warn_if_named_devin(options[:format])
      allowed = %i[format split_rules on_conflict managed_region].to_set
      unknown = options.keys.to_set - allowed
      return if unknown.empty?

      raise ArgumentError, "Unknown option(s): #{unknown.to_a.join(', ')}"
    end

    def build_context_serializer(context, options)
      Serializers::ContextFileSerializer.new(context,
                                             format: options.fetch(:format, :all),
                                             split_rules: options.fetch(:split_rules, true),
                                             on_conflict: options.fetch(:on_conflict, :overwrite),
                                             managed_region: options.fetch(:managed_region, nil),
                                             fingerprint: Fingerprinter.source_fingerprint(AppScope.current_app))
    end

    public

    # Raises {ConfigurationError} when starting the standalone HTTP MCP server in production without a token.
    #
    # Also enforces {Config::Mcp#require_auth_in_production} when +true+, regardless of Rails env.
    #
    # @return [void]
    # @raise [RailsAiBridge::ConfigurationError] when HTTP MCP starts without a required auth mechanism
    def validate_http_mcp_server_in_production!
      return unless Rails.env.production? || configuration.mcp.require_auth_in_production
      return if Mcp::Authenticator.any_configured?

      raise ConfigurationError,
            'rails_ai_bridge: HTTP MCP in production requires an auth mechanism ' \
            "(http_mcp_token, mcp_token_resolver, mcp_jwt_decoder, or ENV['#{Mcp::Authenticator::TOKEN_ENV_KEY}'])"
    end
  end
end

# Rails integration — loaded by Bundler.require after Rails is booted
require_relative 'rails_ai_bridge/engine' if defined?(Rails::Engine)
