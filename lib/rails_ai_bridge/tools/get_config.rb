# frozen_string_literal: true

module RailsAiBridge
  module Tools
    # MCP tool exposing application configuration (cache, session, timezone, middleware, initializers).
    class GetConfig < BaseTool
      tool_name 'rails_get_config'
      description 'Get Rails application configuration including cache store, session store, timezone, middleware stack, and initializers. ' \
                  'Use it for how the app is set up, not for database or route facts. ' \
                  'Needs the :config introspector, which the default :standard preset leaves out.'

      input_schema(
        properties: {
          format: {
            type: 'string',
            enum: %w[json markdown],
            description: 'Output format. Default: markdown.'
          }
        }
      )

      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      # @param format [String] +markdown+ (default) or +json+ (adds +structuredContent+, see {OutputSchemas})
      # @param _server_context [Object, nil] reserved for MCP transport metadata (unused)
      # @return [MCP::Tool::Response] markdown configuration summary, JSON, or an error message
      def self.call(format: 'markdown', _server_context: nil)
        data = cached_section(:config)
        return text_response(unavailable_message(data)) if !data || data[:error]

        formatter = ResponseFormatter.new(data, format: format)
        formatter.json? ? json_response(data) : text_response(formatter.format)
      end

      # @param data [Hash, nil] +:config+ section, missing or carrying +:error+
      # @return [String]
      def self.unavailable_message(data)
        return 'Config introspection not available. Add :config to introspectors or use `config.preset = :full`.' unless data

        "Config introspection failed: #{data[:error]}"
      end
      private_class_method :unavailable_message

      # @private
      # Formats +:config+ introspection hash as markdown for {GetConfig}.
      class ResponseFormatter
        # Plain-text rendering of +:timezone_confirmed+ (#342), shared with the context-file formatter.
        TIMEZONE_CONFIRMED_TEXT = ConfigLabels::TIMEZONE_CONFIRMED

        def initialize(config_data, format: 'markdown')
          @config_data = config_data
          @format = format
        end

        # @return [Boolean] +true+ when the caller asked for +format: "json"+
        def json?
          @format == 'json'
        end

        def format
          lines = ['# Application Configuration', '']
          lines << "- **Cache store:** #{@config_data[:cache_store]}" if @config_data[:cache_store]
          lines << "- **Session store:** #{@config_data[:session_store]}" if @config_data[:session_store]
          lines << "- **Timezone:** #{@config_data[:timezone]}" if @config_data[:timezone]
          confirmed = TIMEZONE_CONFIRMED_TEXT[@config_data[:timezone_confirmed]]
          lines << "- **Timezone confirmed:** #{confirmed}" if confirmed

          if @config_data[:middleware_stack]&.any?
            lines << '' << '## Middleware Stack'
            @config_data[:middleware_stack].each { |m| lines << "- #{m}" }
          end

          if @config_data[:initializers]&.any?
            lines << '' << '## Initializers'
            @config_data[:initializers].each { |i| lines << "- `#{i}`" }
          end

          if @config_data[:current_attributes]&.any?
            lines << '' << '## CurrentAttributes'
            @config_data[:current_attributes].each { |c| lines << "- `#{c}`" }
          end

          lines.join("\n")
        end
      end
    end
  end
end
