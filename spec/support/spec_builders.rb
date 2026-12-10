# frozen_string_literal: true

require 'rack'
require 'rack/mock'

# Builds {RailsAiBridge::Registry::ContextToolSpec} values for provider specs.
module ContextToolSpecHelpers
  # @param name [String] provider tool name
  # @return [RailsAiBridge::Registry::ContextToolSpec] a tool with no field mapping
  def simple_tool(name = 'get_status')
    RailsAiBridge::Registry::ContextToolSpec.new(name: name, field: nil, arguments: nil)
  end

  # @param name [String] provider tool name
  # @param field [String] response field the tool maps to
  # @param arguments [Hash, nil] fixed tool arguments
  # @return [RailsAiBridge::Registry::ContextToolSpec] a tool mapped to +field+
  def mapped_tool(name: 'get_invoice', field: 'invoices', arguments: { 'limit' => 5 })
    RailsAiBridge::Registry::ContextToolSpec.new(name: name, field: field, arguments: arguments)
  end
end

# Builds {RailsAiBridge::Registry::ResolvedSkill} values for skill and agent tool specs.
module ResolvedSkillHelpers
  # @return [RailsAiBridge::Registry::ResolvedSkill]
  def build_resolved(name:, pack:, content:, path: "/cache/#{pack}/#{name}.md")
    RailsAiBridge::Registry::ResolvedSkill.new(name: name, pack: pack, path: path, content: content)
  end
end

# Builds Rack requests against the MCP endpoint for auth specs.
module RackRequestHelpers
  # @param token [String, nil] bearer token; sets HTTP_AUTHORIZATION when given
  # @param headers [Hash] raw Rack env headers
  # @return [Rack::Request]
  def build_request(token: nil, headers: {})
    headers = headers.merge('HTTP_AUTHORIZATION' => "Bearer #{token}") if token
    Rack::Request.new(Rack::MockRequest.env_for('/mcp', headers))
  end
end
