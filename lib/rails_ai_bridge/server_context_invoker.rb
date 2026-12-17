# frozen_string_literal: true

module RailsAiBridge
  # Internal mixin shared by the two MCP tool wrappers (InstrumentedTool and
  # ToolResultCache::CachedTool): it adapts +call+ to whichever keyword the
  # wrapped tool uses for transport metadata.
  #
  # @api private
  module ServerContextInvoker
    KEYWORD_PARAM_TYPES = %i[key keyreq].freeze
    KEYWORD_CONTEXT_NAMES = %i[server_context _server_context].freeze

    # Invokes the wrapped tool, forwarding the transport context under the
    # keyword the tool's +call+ method accepts.
    #
    # @param arguments [Hash] tool arguments from the client
    # @param server_context [Object, nil] transport metadata
    # @return [MCP::Tool::Response]
    def invoke_tool(arguments, server_context)
      case @server_context_param
      when :server_context
        @tool_class.call(**arguments, server_context: server_context)
      when :_server_context
        @tool_class.call(**arguments, _server_context: server_context)
      else
        @tool_class.call(**arguments)
      end
    end

    # Detects which keyword the tool's +call+ method reserves for transport
    # metadata. A +**+ parameter is treated as +:server_context+.
    #
    # @param tool [Class] the wrapped MCP tool class
    # @return [Symbol, nil]
    def self.detect_server_context_param(tool)
      select_server_context_param(tool.method(:call).parameters)
    rescue NameError
      nil
    end

    def self.select_server_context_param(parameters)
      keyword_names = parameters.filter_map { |type, name| name if KEYWORD_PARAM_TYPES.include?(type) }
      KEYWORD_CONTEXT_NAMES.find { |name| keyword_names.include?(name) } ||
        (:server_context if parameters.any? { |type, _| type == :keyrest })
    end
    private_class_method :select_server_context_param

    private :invoke_tool
  end
end
