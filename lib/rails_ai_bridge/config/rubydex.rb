# frozen_string_literal: true

module RailsAiBridge
  module Config
    # Holds rubydex semantic analysis configuration settings.
    #
    # Rubydex is an optional dependency providing static semantic analysis
    # of Ruby codebases via Shopify's rubydex toolkit.
    class Rubydex
      # @return [Boolean] whether rubydex integration is enabled
      attr_accessor :rubydex_enabled

      # @return [String] path to store the rubydex index (relative to Rails.root)
      attr_accessor :rubydex_index_path

      # @deprecated Nothing reads this flag; add +:semantic+ to +config.introspectors+ instead.
      #   Setting it warns via {RailsAiBridge.deprecator}. Removed in 6.0.
      # @return [Boolean] stored value (has no effect)
      attr_reader :semantic_introspector_enabled

      # @deprecated Nothing reads this flag. Setting it warns via {RailsAiBridge.deprecator}.
      #   Removed in 6.0.
      # @return [Symbol] stored value (has no effect)
      attr_reader :semantic_context_depth

      # @return [Float] ratio of changed files that triggers a full rebuild (0.0–1.0)
      attr_accessor :rubydex_incremental_threshold

      # @return [Boolean] whether to persist file mtimes across process restarts
      attr_accessor :rubydex_persist_index

      def initialize
        @rubydex_enabled = true
        @rubydex_index_path = 'tmp/rubydex_index'
        @semantic_introspector_enabled = false
        @semantic_context_depth = :standard
        @rubydex_incremental_threshold = 0.3
        @rubydex_persist_index = false
      end

      # @deprecated See {#semantic_introspector_enabled}.
      # @param value [Boolean]
      def semantic_introspector_enabled=(value)
        warn_no_effect(:semantic_introspector_enabled)
        @semantic_introspector_enabled = value
      end

      # @deprecated See {#semantic_context_depth}.
      # @param value [Symbol]
      def semantic_context_depth=(value)
        warn_no_effect(:semantic_context_depth)
        @semantic_context_depth = value
      end

      private

      # :reek:UtilityFunction
      def warn_no_effect(key)
        RailsAiBridge.deprecator.warn(
          "config.#{key} has no effect and will be removed in rails-ai-bridge 6.0; remove it from your initializer."
        )
      end
    end
  end
end
