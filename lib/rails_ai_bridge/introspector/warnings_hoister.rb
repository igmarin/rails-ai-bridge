# frozen_string_literal: true

module RailsAiBridge
  class Introspector
    # Moves any +:warnings+ array out of each section result into one
    # top-level list, so sections keyed by name (e.g. +:models+) stay clean
    # for serializers while partial-result warnings stay visible.
    #
    # @example
    #   results = { models: { 'User' => {}, warnings: ['eager load failed: LoadError: x'] } }
    #   WarningsHoister.call(results) #=> { warnings: ['models: eager load failed: LoadError: x'] }
    #   results                      #=> { models: { 'User' => {} } }
    module WarningsHoister
      # @param results [Hash{Symbol => Object}] section results (mutated: +:warnings+ removed)
      # @return [Hash{Symbol => Array<String>}] +{ warnings: [...] }+, or +{}+ when none
      def self.call(results)
        warnings = results.flat_map { |name, section| extract(name, section) }
        warnings.empty? ? {} : { warnings: warnings }
      end

      # @param name [Symbol] section name used as the warning prefix
      # @param section [Object] section result
      # @return [Array<String>]
      def self.extract(name, section)
        return [] unless section.is_a?(Hash) && section.key?(:warnings)

        Array(section.delete(:warnings)).map { |warning| "#{name}: #{warning}" }
      end
      private_class_method :extract
    end
  end
end
