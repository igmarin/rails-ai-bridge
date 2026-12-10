# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    class ViewIntrospector
      # Accumulates shared and controller-specific partial templates.
      #
      # Input: relative partial paths fed one at a time through {#add}. Partials under a top-level
      # +shared/+ or +application/+ directory (including nested ones) are shared; the rest are grouped
      # by directory. Output: +{ shared: [...], per_controller: { "dir" => [...] } }+ with sorted lists.
      #
      # @api private
      class PartialIndex
        # Top-level view directories whose nested partials are considered shared.
        #
        # @return [Array<String>]
        SHARED_PARTIAL_DIRECTORIES = %w[shared application].freeze

        # Initializes empty shared and per-controller partial collections.
        #
        # @return [void]
        def initialize
          @shared = []
          @per_controller = {}
        end

        # Adds one relative view path when it represents a partial.
        #
        # @param relative [String] path relative to the logical +app/views+ directory
        # @return [void]
        def add(relative)
          dir = File.dirname(relative)
          name = File.basename(relative)

          if SHARED_PARTIAL_DIRECTORIES.include?(dir.split('/').first)
            @shared << name
          else
            @per_controller.fetch(dir) { |key| @per_controller[key] = [] } << name
          end
        end

        # Returns sorted shared and per-controller partial lists.
        #
        # @return [Hash] partial metadata with +:shared+ and +:per_controller+ keys
        def to_h
          { shared: @shared.sort, per_controller: @per_controller.transform_values(&:sort) }
        end
      end
      private_constant :PartialIndex
    end
  end
end
