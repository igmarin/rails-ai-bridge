# frozen_string_literal: true

module RailsAiBridge
  class RubydexAdapter
    # Counts method-like definitions across rubydex declarations.
    #
    # Replaces the nested conditional counting in the adapter with a flat,
    # testable pipeline. A definition is considered a method when its name
    # includes parentheses or it is classified as a method type by the
    # serializer.
    class MethodCounter
      # @param serializer [Serializer] for declaration_type classification
      def initialize(serializer:)
        @serializer = serializer
      end

      # Counts method definitions across declarations.
      #
      # @param declarations [Array<Object>] rubydex declaration objects
      # @return [Integer] total method count
      # @raise [StandardError] rescued internally, returns 0
      # :reek:TooManyStatements -- count, one summary log and logged rescue
      def count(declarations)
        failures = Failures.new
        total = declarations.sum { |decl| self.class.method_count_for(decl, @serializer, failures) }
        failures.log
        total
      rescue StandardError => error
        MethodCounter.log_warning('rubydex.method_count_failed', error)
        0
      end

      # Per-element failures seen during one {#count} call. Keeps only the
      # first error and a tally, so one bad node type logs one line, not one
      # line per definition.
      class Failures
        def initialize
          @count = 0
          @first = nil
        end

        # @param event [String] event name of the failure
        # @param error [StandardError] the rescued error
        # @return [void]
        def record(event, error)
          @first = [event, error] if @count.zero?
          @count += 1
        end

        # Logs one warning for every recorded failure, if there were any.
        # @return [void]
        def log
          return unless @first

          event, error = @first
          MethodCounter.log_warning(event, error, suffix: " (#{@count} failure(s) in this count)")
        end
      end

      # :reek:TooManyStatements -- guard, count and recorded rescue
      def self.method_count_for(decl, serializer, failures = Failures.new)
        defs = decl.try(:definitions)
        return 0 unless defs

        defs.count { |defn| method_like?(defn, serializer, failures) }
      rescue StandardError => error
        failures.record('rubydex.method_count_for_failed', error)
        0
      end

      def self.method_like?(defn, serializer, failures = Failures.new)
        defn.name.to_s.include?('(') || serializer.declaration_type(defn) == 'method'
      rescue StandardError => error
        failures.record('rubydex.method_like_failed', error)
        false
      end

      # Logs a rescued error with a sanitized message; public only so
      # {#count} and {Failures} can reach it.
      #
      # @api private
      # @param event [String] event name
      # @param error [StandardError] the rescued error
      # @param suffix [String] text appended to the line
      # @return [void]
      def self.log_warning(event, error, suffix: '')
        message = Registry::MessageSanitizer.sanitize(error.message)
        SafeLogger.warn("[rails-ai-bridge] #{event}: #{error.class}: #{message}#{suffix}")
      end
    end
  end
end
