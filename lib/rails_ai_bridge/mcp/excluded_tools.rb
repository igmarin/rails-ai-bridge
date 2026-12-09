# frozen_string_literal: true

module RailsAiBridge
  module Mcp
    # Applies +config.excluded_tools+ (#338): built-in tools named there are not registered
    # with the MCP server. Unknown names raise {RailsAiBridge::ConfigurationError} with a
    # did-you-mean suggestion, so a typo fails at server boot instead of silently exposing the tool.
    #
    # @example
    #   ExcludedTools.new(%w[rails_get_view], known: Server::TOOLS.map(&:tool_name)).reject_from(tools)
    class ExcludedTools
      # @param names [Array<String, Symbol>, nil] configured tool names
      # @param known [Array<String>] built-in tool names
      def initialize(names, known:)
        @names = Array(names).map(&:to_s)
        @known = known
      end

      # @param tools [Array<Class>] tool classes responding to +tool_name+
      # @return [Array<Class>] +tools+ without the excluded ones
      # @raise [RailsAiBridge::ConfigurationError] when a configured name is not a built-in tool
      def reject_from(tools)
        excluded = validated_names
        tools.reject { |tool| excluded.include?(tool.tool_name) }
      end

      private

      def validated_names
        unknown = @names - @known
        raise ConfigurationError, unknown_message(unknown) if unknown.any?

        @names
      end

      def unknown_message(unknown)
        "rails_ai_bridge: config.excluded_tools names unknown tool(s): #{unknown.map { |name| describe(name) }.join(', ')}. " \
          "Built-in tools: #{@known.sort.join(', ')}"
      end

      def describe(name)
        quoted = name.inspect
        suggestion = suggestions_for(name).first
        suggestion ? "#{quoted} (did you mean #{suggestion.inspect}?)" : quoted
      end

      def suggestions_for(name)
        return [] unless defined?(DidYouMean::SpellChecker)

        DidYouMean::SpellChecker.new(dictionary: @known).correct(name)
      end
    end
  end
end
