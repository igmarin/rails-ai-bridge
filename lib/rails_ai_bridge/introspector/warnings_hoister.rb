# frozen_string_literal: true

module RailsAiBridge
  class Introspector
    # Moves any +:warnings+ array out of each section result into one
    # top-level list, so sections keyed by name (e.g. +:models+) stay clean
    # for serializers while partial-result warnings stay visible.
    #
    # Section hashes are copied, never mutated, so frozen or reused results
    # from custom introspectors are left untouched.
    #
    # @example
    #   results = { models: { 'User' => {}, warnings: ['eager load failed: LoadError: x'] } }
    #   WarningsHoister.call(results)
    #   #=> { models: { 'User' => {} }, warnings: ['models: eager load failed: LoadError: x'] }
    module WarningsHoister
      # @param results [Hash{Symbol => Object}] section results (not mutated)
      # @return [Hash{Symbol => Object}] the results with +:warnings+ removed from each section,
      #   plus a top-level +:warnings+ list when any section reported one
      # :reek:TooManyStatements -- reek counts each block; the method is three lines
      def self.call(results)
        warnings = results.flat_map { |name, section| prefixed(name, section) }
        cleaned = results.transform_values { |section| without_warnings(section) }
        warnings.any? ? cleaned.merge(warnings: warnings) : cleaned
      end

      # @return [Object] a copy of +section+ without +:warnings+, or +section+ itself
      def self.without_warnings(section)
        warned?(section) ? section.except(:warnings) : section
      end

      # @return [Boolean] whether +section+ is a Hash carrying a +:warnings+ key
      def self.warned?(section)
        section.is_a?(Hash) && section.key?(:warnings)
      end

      # @return [Array<String>] the section's warnings prefixed with its name
      def self.prefixed(name, section)
        warned?(section) ? Array(section[:warnings]).map { |warning| "#{name}: #{warning}" } : []
      end
      private_class_method :warned?, :prefixed, :without_warnings
    end
  end
end
