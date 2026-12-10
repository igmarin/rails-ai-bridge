# frozen_string_literal: true

module RailsAiBridge
  module Mcp
    # Distributed, fixed-window rate limiter backed by +Rails.cache+ (or any
    # +ActiveSupport::Cache::Store+). Use it when the MCP HTTP endpoint runs
    # behind multiple processes and the default in-memory limiter is insufficient.
    #
    # The limiter relies on the cache's +increment+ operation when available and
    # falls back to read/write for stores that do not support atomic increments.
    class CacheRateLimiter
      # @param max_requests [Integer] allowed hits per window per client IP
      # @param window_seconds [Integer] TTL for each client's counter
      # @param cache [Object, nil] +ActiveSupport::Cache::Store+; defaults to +Rails.cache+
      # @param key_prefix [String] prefix for cache keys; defaults to +config.mcp.rate_limiter_key_prefix+
      def initialize(max_requests:, window_seconds:, cache: nil,
                     key_prefix: RailsAiBridge.configuration.mcp.rate_limiter_key_prefix || 'rab:rl')
        @max_requests = max_requests
        @window_seconds = window_seconds.to_i
        @cache = cache
        @key_prefix = key_prefix
      end

      # @param ip [String, nil] client identifier (blank values share the +unknown+ bucket)
      # @return [Boolean] +true+ if the request may proceed
      def allow?(ip)
        store = cache_store
        return true unless store

        key = cache_key(ip)
        count = increment(store, key)
        count <= @max_requests
      end

      private

      def cache_store
        @cache || (defined?(Rails) && Rails.cache)
      end

      def cache_key(ip)
        client = ip.to_s.presence || 'unknown'
        "#{@key_prefix}:#{client}"
      end

      def increment(store, key)
        if store.respond_to?(:increment)
          store.increment(key, 1, expires_in: @window_seconds) || fallback_increment(store, key)
        else
          fallback_increment(store, key)
        end
      rescue StandardError
        fallback_increment(store, key)
      end

      # :reek:TooManyStatements -- two store strategies plus the fail-open rescue, kept together
      def fallback_increment(store, key)
        if store.respond_to?(:increment)
          store.write(key, 0, expires_in: @window_seconds, unless_exist: true)
          store.increment(key, 1) || (store.read(key).to_i + 1)
        else
          store.write(key, store.read(key).to_i + 1, expires_in: @window_seconds)
          store.read(key).to_i
        end
      rescue StandardError => error
        log_degradation(error, key)
        1
      end

      # Rate limiting is best-effort: when the cache store is broken we fail open
      # (allow the request) instead of taking down the MCP HTTP endpoint, but the
      # degradation must be visible — a silent fail-open is indistinguishable from
      # "no traffic" during an incident. The message is sanitized (store errors can carry
      # connection URLs with credentials), and a failing logger never blocks the fail-open.
      # :reek:UtilityFunction -- writes to Rails.logger; needs no limiter state
      def log_degradation(error, key)
        logger = defined?(Rails) && Rails.logger
        return unless logger

        message = Registry::MessageSanitizer.sanitize(error.message)
        logger.warn(
          'rails-ai-bridge: CacheRateLimiter degraded - cache store error ' \
          "(#{error.class}: #{message}); failing open for key #{key}"
        )
      rescue StandardError
        nil
      end
    end
  end
end
