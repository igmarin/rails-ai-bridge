# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    # Extracts application configuration: cache store, session store,
    # timezone, middleware stack, initializers, credentials keys.
    class ConfigIntrospector
      attr_reader :app, :path_resolver

      # @param app [Rails::Application] host Rails application
      def initialize(app)
        @app = app
        @path_resolver = PathResolver.new(app)
        @timezone_introspector = Introspectors::TimezoneIntrospector.new(app)
      end

      # Builds a read-only summary of runtime configuration signals.
      #
      # @return [Hash] cache, session, middleware, initializer, and CurrentAttributes metadata
      # @example Timezone metadata within the returned config
      #   introspector.call.slice(:timezone, :timezone_confirmed)
      #   # => { timezone: "UTC", timezone_confirmed: true }
      def call
        timezone_facts = @timezone_introspector.call
        # Preserve the error contract: a failing timezone read must surface as
        # { error: msg }, exactly as before this introspector was extracted.
        return timezone_facts if timezone_facts[:error]

        build_result(timezone_facts)
      rescue StandardError => error
        { error: error.message }
      end

      private

      # @param timezone_facts [Hash] output of {TimezoneIntrospector#call}
      # @return [Hash] the config section payload
      def build_result(timezone_facts)
        result = {
          cache_store: detect_cache_store,
          session_store: detect_session_store,
          queue_adapter: detect_queue_adapter,
          cable_adapter: detect_cable_adapter,
          timezone: timezone_facts[:time_zone],
          timezone_confirmed: timezone_facts[:time_zone_confirmed],
          middleware_stack: extract_middleware,
          initializers: extract_initializers,
          current_attributes: detect_current_attributes
        }
        result[:credentials_keys] = extract_credentials_keys if RailsAiBridge.configuration.expose_credentials_key_names
        result
      end

      def root
        app.root.to_s
      end

      # :reek:TooManyStatements -- case on the store type plus a logged rescue
      def detect_cache_store
        store = app.config.cache_store
        case store
        when Symbol then store.to_s
        when Array then store.first.to_s
        else store.class.name
        end
      rescue StandardError => error
        log_warning('config.cache_store_failed', error)
        'unknown'
      end

      def detect_session_store
        app.config.session_store&.name
      rescue StandardError => error
        log_warning('config.session_store_failed', error)
        'unknown'
      end

      # :reek:TooManyStatements -- guard, lookup and logged rescue
      def detect_queue_adapter
        return 'unknown' unless app.config.respond_to?(:active_job)

        adapter = app.config.active_job&.queue_adapter
        adapter.is_a?(Symbol) ? adapter.to_s : adapter.class.name
      rescue StandardError => error
        log_warning('config.queue_adapter_failed', error)
        'unknown'
      end

      # :reek:TooManyStatements -- guard, lookup and logged rescue
      def detect_cable_adapter
        return 'unknown' unless app.config.respond_to?(:action_cable)

        adapter = app.config.action_cable&.adapter
        adapter.is_a?(Symbol) ? adapter.to_s : adapter.class.name
      rescue StandardError => error
        log_warning('config.cable_adapter_failed', error)
        'unknown'
      end

      def extract_middleware
        app.middleware.map { |m| m.name || m.klass.to_s }.uniq
      rescue StandardError => error
        log_warning('config.middleware_failed', error)
        []
      end

      def extract_initializers
        # Fixed location: app.paths cannot relocate config/initializers, so glob it, not path_resolver.
        dir = File.join(root, 'config/initializers')
        return [] unless Dir.exist?(dir)

        Dir.glob(File.join(dir, '*.rb')).map { |f| File.basename(f) }.sort
      end

      # :reek:TooManyStatements -- guard, key listing and logged rescue
      def extract_credentials_keys
        creds = app.credentials
        return [] unless creds.respond_to?(:config)

        creds.config.keys.map(&:to_s).sort
      rescue StandardError => error
        log_warning('config.credentials_keys_failed', error)
        []
      end

      # :reek:TooManyStatements -- per-file read, match and logged rescue
      def detect_current_attributes
        path_resolver.files_for('app/models', extension: 'rb').filter_map do |path|
          content = File.read(path)
          File.basename(path, '.rb').camelize if content.match?(/< ActiveSupport::CurrentAttributes|< Rails::CurrentAttributes/)
        rescue StandardError => error
          log_warning('config.current_attributes_read_failed', error)
          nil
        end
      end

      # Sanitized one-line warning, same shape as +RubydexAdapter::MethodCounter.log_warning+.
      #
      # @param event [String] event name
      # @param error [StandardError] the rescued error
      # @return [void]
      # :reek:UtilityFunction -- formats the rescued error; no instance state needed
      def log_warning(event, error)
        message = Registry::MessageSanitizer.sanitize(error.message)
        SafeLogger.warn("[rails-ai-bridge] #{event}: #{error.class}: #{message}")
      end
    end
  end
end
