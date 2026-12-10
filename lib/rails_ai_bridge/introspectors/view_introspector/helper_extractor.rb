# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    class ViewIntrospector
      # Lists helper modules and the methods they define.
      #
      # Input: a {PathResolver} for the host app; reads every +.rb+ file under the logical
      # +app/helpers+ paths and scans it with a regex for +def+ lines (no code is loaded).
      # Files that cannot be read are skipped. Output: +[{ file: "posts_helper.rb", methods: [...] }]+
      # sorted by +:file+.
      #
      # @api private
      class HelperExtractor
        # @param path_resolver [PathResolver] resolver for the host app's configured paths
        def initialize(path_resolver)
          @path_resolver = path_resolver
        end

        # @return [Array<Hash>] helper descriptors with +:file+ and +:methods+ keys
        def call
          helpers = @path_resolver.files_for('app/helpers', extension: 'rb').filter_map { |path| describe(path) }
          helpers.sort_by { |helper| helper[:file] }
        end

        private

        # @param path [String] absolute helper file path
        # @return [Hash, nil] helper descriptor, or nil when the file cannot be read
        def describe(path)
          relative = @path_resolver.logical_file_path(path, logical_path: 'app/helpers').delete_prefix('app/helpers/')
          { file: relative, methods: File.read(path).scan(/^\s*def\s+(\w+)/).flatten }
        rescue StandardError
          nil
        end
      end
      private_constant :HelperExtractor
    end
  end
end
