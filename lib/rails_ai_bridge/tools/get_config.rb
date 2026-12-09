# frozen_string_literal: true

module RailsAiBridge
  module Tools
    # MCP tool exposing application configuration (cache, session, timezone, middleware, initializers).
    class GetConfig < BaseTool
      tool_name 'rails_get_config'
      description 'Get Rails application configuration including cache store, session store, timezone, middleware stack, and initializers.'

      input_schema(properties: {})

      annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

      # @param _server_context [Object, nil] reserved for MCP transport metadata (unused)
      # @return [MCP::Tool::Response] markdown configuration summary or an error message
      def self.call(_server_context: nil)
        data = cached_section(:config)
        return text_response('Config introspection not available. Add :config to introspectors or use `config.preset = :full`.') unless data
        return text_response("Config introspection failed: #{data[:error]}") if data[:error]

        formatter = ResponseFormatter.new(data)
        text_response(formatter.format)
      end

      # @private
      # Formats +:config+ introspection hash as markdown for {GetConfig}.
      class ResponseFormatter
        # Plain-text rendering of +:timezone_confirmed+ (#342). +nil+ (key absent) renders nothing.
        TIMEZONE_CONFIRMED_TEXT = {
          true => 'yes, Time.zone matches config.time_zone at runtime',
          false => 'no, configured value only'
        }.freeze

        def initialize(config_data)
          @config_data = config_data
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
