# frozen_string_literal: true

module RailsAiBridge
  module Tools
    # Static "next call" suggestions appended to tool answers when
    # +config.next_call_hints+ is +true+ (off by default). One fixed follow-up
    # per tool; no model call, no state.
    module NextCallHints
      # tool name => [suggested tool, why]
      MAP = {
        'rails_get_schema' => ['rails_get_model_details', 'associations, validations and scopes for a table\'s model'],
        'rails_get_model_details' => ['rails_get_context', 'the model with its routes, controller and tests in one call'],
        'rails_get_routes' => ['rails_get_controllers', 'filters and strong params behind a route'],
        'rails_get_controllers' => ['rails_get_view', 'the templates an action renders'],
        'rails_get_view' => ['rails_get_stimulus', 'the Stimulus controllers a view uses'],
        'rails_get_stimulus' => ['rails_get_view', 'the views that use a Stimulus controller'],
        'rails_get_context' => ['rails_get_test_info', 'how to run the related tests'],
        'rails_get_test_info' => ['rails_search_code', 'find a specific test or helper'],
        'rails_get_gems' => ['rails_get_config', 'how the app configures those gems'],
        'rails_get_config' => ['rails_get_conventions', 'the patterns the app follows'],
        'rails_get_conventions' => ['rails_get_context', 'apply those conventions to one model or controller'],
        'rails_search_code' => ['rails_explain_symbol', 'source and callers of a symbol you found'],
        'rails_search_semantic' => ['rails_get_context', 'full context for the best match'],
        'rails_explain_symbol' => ['rails_search_code', 'every place the symbol is used'],
        'rails_query' => ['rails_get_schema', 'column types and indexes for the tables queried'],
        'rails_read_logs' => ['rails_search_code', 'the code behind an error in the log'],
        'rails_list_registry' => ['rails_resolve_skill', 'load one skill from the registry'],
        'rails_resolve_skill' => ['rails_use_skill', 'apply the resolved skill'],
        'rails_list_context_providers' => ['rails_get_provider_context', 'fetch context from a listed provider']
      }.freeze

      # @param tool_name [String, nil] name of the tool that produced the answer
      # @return [String] a leading blank line plus one hint line, or +""+ when
      #   hints are off or the tool has no suggestion
      def self.for(tool_name)
        return '' unless RailsAiBridge.configuration.next_call_hints

        suggested, why = MAP[tool_name]
        suggested ? "\n\n_Next call: `#{suggested}` for #{why}._" : ''
      end

      # Appends the hint to a tool answer, except when the answer is a JSON document
      # (+format: "json"+, +rails_query+, +rails_read_logs+): a trailing line would make it invalid.
      #
      # @param tool_name [String, nil]
      # @param text [String] the tool answer
      # @return [String]
      def self.append(tool_name, text)
        json_document?(text) ? text : text + self.for(tool_name)
      end

      # @param text [String]
      # @return [Boolean]
      def self.json_document?(text)
        stripped = text.strip
        return false unless stripped.start_with?('{', '[')

        JSON.parse(stripped)
        true
      rescue JSON::ParserError
        false
      end
      private_class_method :json_document?
    end
  end
end
