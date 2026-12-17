# frozen_string_literal: true

module RailsAiBridge
  # Internal mixin shared by the two MCP tool wrappers (InstrumentedTool and
  # ToolResultCache::CachedTool): it adapts +call+ to whichever keyword the
  # wrapped tool uses for transport metadata.
  #
  # @api private
  module ServerContextInvoker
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

    # Detects the keyword the tool's +call+ method reserves for transport
    # metadata: +:server_context+, +:_server_context+, or +**+ (treated as
    # +:server_context+); +nil+ when the method takes none.
    #
    # @param tool [Class] the wrapped MCP tool class
    # @return [Symbol, nil]
    def detect_server_context_param(tool)
      parameters = tool.method(:call).parameters
      keyish = %i[key keyreq].freeze
      return :server_context if parameters.any? { |type, name| name == :server_context && keyish.include?(type) }
      return :_server_context if parameters.any? { |type, name| name == :_server_context && keyish.include?(type) }
      return :server_context if parameters.any? { |type, _| type == :keyrest }

      nil
    rescue NameError
      nil
    end

    private :invoke_tool, :detect_server_context_param
  end
end
