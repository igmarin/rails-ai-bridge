# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    class ViewIntrospector
      # Accumulates renderable templates grouped by controller directory.
      #
      # Input: relative view paths fed one at a time through {#add}. Layouts (+layouts/+) and
      # partials (+_name+) are ignored. Output: +{ "controller/dir" => ["file", ...] }+ with sorted lists.
      #
      # @api private
      class TemplateIndex
        # Initializes an empty template index.
        #
        # @return [void]
        def initialize
          @templates = {}
        end

        # Adds one relative view path when it represents a renderable template.
        #
        # @param relative [String] path relative to the logical +app/views+ directory
        # @return [void]
        def add(relative)
          basename = File.basename(relative)
          return if relative.start_with?('layouts/')
          return if basename.start_with?('_')

          @templates.fetch(File.dirname(relative)) do |controller|
            @templates[controller] = []
          end << basename
        end

        # Returns sorted templates grouped by controller directory.
        #
        # @return [Hash{String=>Array<String>}] template filenames keyed by controller path
        def to_h
          @templates.transform_values(&:sort)
        end
      end
      private_constant :TemplateIndex
    end
  end
end
