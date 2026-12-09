# frozen_string_literal: true

module RailsAiBridge
  # Builds and caches introspection snapshots for MCP tools and resources.
  # This keeps all runtime reads aligned behind one explicit boundary.
  class ContextProvider
    @cache = Hash.new { |hash, key| hash[key] = { sections: {} } }
    @mutex = Mutex.new

    class << self
      # Returns the latest introspection snapshot for the given app, reusing a
      # cached value while the TTL is valid and the fingerprint is unchanged.
      #
      # @param app [Rails::Application] application to introspect
      # @return [Hash] introspection payload
      def fetch(app = nil)
        app ||= AppScope.current_app
        mutex.synchronize do
          cached = cache[cache_key(app)]
          return rebuild(app) unless cached[:full]

          current_fingerprint = Fingerprinter::CachedSnapshot.fetch(app)
          return cached[:full][:context] if ttl_valid?(cached[:full]) && current_fingerprint == cached[:full][:fingerprint]

          rebuild(app, fingerprint: current_fingerprint)
        end
      end

      # Returns a single introspection section using a dedicated cache entry for
      # that section. If a valid full snapshot is already cached, reuse it.
      #
      # @param section [Symbol] introspector key to retrieve
      # @param app [Rails::Application] application to introspect
      # @return [Object, nil] requested section payload
      def fetch_section(section, app = nil)
        app ||= AppScope.current_app
        mutex.synchronize do
          key = cache_key(app)
          cached = cache[key]
          current_fingerprint = Fingerprinter::CachedSnapshot.fetch(app)

          full = cached[:full]
          return full[:context][section] if full && ttl_valid?(full) && current_fingerprint == full[:fingerprint]

          section_entry = cached[:sections][section]
          return section_entry[:context] if section_entry && ttl_valid?(section_entry) && current_fingerprint == section_entry[:fingerprint]

          rebuild_section(section, app, fingerprint: current_fingerprint)
        end
      end

      # Introspection warnings recorded for the given sections by the last
      # {fetch} or {fetch_section} (per-section reads otherwise drop the
      # top-level +:warnings+ list). Read-only: never introspects.
      #
      # @param sections [Array<Symbol>] introspector keys
      # @param app [Rails::Application]
      # @return [Array<String>] warnings, each prefixed with its section name
      def section_warnings(sections, app = nil)
        app ||= AppScope.current_app
        mutex.synchronize do
          cached = cache[cache_key(app)][:sections]
          sections.flat_map { |section| Array(cached.dig(section, :warnings)) }
        end
      end

      # Clears all cached snapshots.
      #
      # @return [void]
      def reset!
        mutex.synchronize do
          @cache = build_cache_store
        end
        Fingerprinter::CachedSnapshot.reset!
      end

      private

      attr_reader :cache, :mutex

      # Builds the default cache structure for full snapshots and per-section entries.
      #
      # @return [Hash]
      def build_cache_store
        Hash.new { |hash, key| hash[key] = { sections: {} } }
      end

      def rebuild(app, fingerprint: nil)
        context = RailsAiBridge.introspect(app)
        key = cache_key(app)
        cache[key][:full] = {
          context: context,
          fingerprint: fingerprint || Fingerprinter::CachedSnapshot.fetch(app),
          fetched_at: monotonic_now
        }
        context.each do |section_name, section_value|
          next unless section_name.is_a?(Symbol)
          next if metadata_key?(section_name)

          cache[key][:sections][section_name] = {
            context: section_value,
            fingerprint: cache[key][:full][:fingerprint],
            fetched_at: cache[key][:full][:fetched_at],
            warnings: warnings_for_section(context[:warnings], section_name)
          }
        end
        context
      end

      # @param warnings [Array<String>, nil] hoisted, section-prefixed warnings
      # @param section_name [Symbol]
      # @return [Array<String>] the warnings that belong to +section_name+
      def warnings_for_section(warnings, section_name)
        prefix = "#{section_name}: "
        Array(warnings).select { |warning| warning.start_with?(prefix) }
      end

      def rebuild_section(section, app, fingerprint:)
        context = RailsAiBridge.introspect(app, only: [section])
        cache[cache_key(app)][:sections][section] = {
          context: context[section],
          fingerprint: fingerprint,
          fetched_at: monotonic_now,
          warnings: Array(context[:warnings])
        }
        context[section]
      end

      def ttl_valid?(cached)
        (monotonic_now - cached[:fetched_at]) < RailsAiBridge.configuration.cache_ttl
      end

      def monotonic_now
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end

      # Includes the introspector selection, so changing +preset+ (or anything else that
      # changes +effective_introspectors+) within the TTL rebuilds instead of reusing.
      def cache_key(app)
        root = app.respond_to?(:root) ? app.root.to_s : ''
        env = defined?(Rails) && Rails.respond_to?(:env) ? Rails.env : 'development'
        "#{app.class.name}:#{root}:#{env}:#{introspector_selection}"
      end

      # @return [String] the introspector keys a rebuild would run
      def introspector_selection
        config = RailsAiBridge.configuration
        (config.effective_introspectors + config.additional_introspectors.keys).join(',')
      end

      def metadata_key?(section_name)
        %i[app_name ruby_version rails_version environment generated_at generator warnings].include?(section_name)
      end
    end
  end
end
