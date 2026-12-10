# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    class ViewIntrospector
      # Infers which template engines the app uses from view file extensions.
      #
      # Input: a {PathResolver} for the host app; globs every file under the logical +app/views+
      # paths. Output: the subset of +erb+, +haml+, +slim+, +jbuilder+ (in that order) whose
      # extension appears at least once. This is a heuristic: no gem or config is inspected.
      #
      # @api private
      class TemplateEngineDetector
        # Engines reported, in output order.
        #
        # @return [Array<String>]
        ENGINES = %w[erb haml slim jbuilder].freeze
        private_constant :ENGINES

        # @param path_resolver [PathResolver] resolver for the host app's configured paths
        def initialize(path_resolver)
          @path_resolver = path_resolver
        end

        # @return [Array<String>] detected engine names
        def call
          found = extensions
          ENGINES.select { |engine| found.include?(engine) }
        end

        private

        # @return [Array<String>] extensions (without the dot) of every file under the view paths
        def extensions
          @path_resolver.glob_for('app/views', '**/*').filter_map do |path|
            File.extname(path).delete('.') unless File.directory?(path)
          end
        end
      end
      private_constant :TemplateEngineDetector
    end
  end
end
