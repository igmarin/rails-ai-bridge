# frozen_string_literal: true

module RailsAiBridge
  module Tools
    # MCP tool summarizing test framework, factories, fixtures, CI, and coverage setup.
    class GetTestInfo < BaseTool
      tool_name 'rails_get_test_info'
      description 'Get test infrastructure: framework, factory and fixture locations, system tests, CI config, coverage setup, ' \
                  'and test helpers. Use it before writing tests or choosing a test command. It does not run tests or report results.'

      input_schema(properties: {})

      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      # @param _server_context [Object, nil] reserved for MCP transport metadata (unused)
      # @return [MCP::Tool::Response] markdown test infrastructure summary or an error message
      def self.call(_server_context: nil)
        data = cached_section(:tests)
        return text_response('Test introspection not available. Add :tests to introspectors.') unless data
        return text_response("Test introspection failed: #{data[:error]}") if data[:error]

        formatted_text = ResponseFormatter.new(data).format
        text_response(formatted_text)
      end

      # @private
      # Formats +:tests+ introspection for {GetTestInfo}.
      class ResponseFormatter
        def initialize(data)
          @data = data
        end

        def format
          lines = ['# Test Infrastructure', '']
          lines << "- **Framework:** #{@data[:framework]}"
          lines << "- **Factories:** #{@data[:factories][:location]} (#{@data[:factories][:count]} files)" if @data[:factories]
          lines << "- **Fixtures:** #{@data[:fixtures][:location]} (#{@data[:fixtures][:count]} files)" if @data[:fixtures]
          lines << "- **System tests:** #{@data[:system_tests][:location]}" if @data[:system_tests]
          lines << "- **CI:** #{@data[:ci_config].join(', ')}" if @data[:ci_config]&.any?
          lines << "- **Coverage:** #{@data[:coverage]}" if @data[:coverage]

          format_helpers(lines)

          lines.join("\n")
        end

        private

        def format_helpers(lines)
          return unless @data[:test_helpers]&.any?

          lines << '' << '## Test Helpers'
          @data[:test_helpers].each { |h| lines << "- `#{h}`" }
        end
      end
    end
  end
end
