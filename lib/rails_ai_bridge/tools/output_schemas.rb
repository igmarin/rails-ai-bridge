# frozen_string_literal: true

require 'mcp'

module RailsAiBridge
  module Tools
    # JSON Schema (2020-12) contracts for the +format: "json"+ answers of the core
    # tools (#378). Tools attach the payload as +structuredContent+ only when JSON
    # is requested; +rails ai:query FORMAT=json+ prints the same payload.
    #
    # The schemas are deliberately NOT declared as MCP +outputSchema+: the MCP spec
    # says a server that declares one MUST return conforming structured content,
    # and the TypeScript SDK client throws when a call returns none. Declaring it
    # would break every default (markdown) call for those clients.
    module OutputSchemas
      # Shared fragments (module-body locals, not constants).
      nullable_string = { type: %w[string null] }.freeze
      string_list = { type: 'array', items: { type: 'string' } }.freeze

      table = {
        type: 'object',
        required: ['columns'],
        properties: {
          columns: {
            type: 'array',
            items: {
              type: 'object',
              required: %w[name type],
              properties: { name: { type: 'string' }, type: { type: 'string' }, null: { type: 'boolean' } }
            }
          },
          indexes: { type: 'array' },
          foreign_keys: { type: 'array' }
        }
      }.freeze

      # +rails_get_schema+: one table (+table:+) or the whole schema (+detail: "full"+).
      SCHEMA = {
        '$defs': { table: table },
        anyOf: [
          {
            type: 'object',
            required: ['tables'],
            properties: {
              adapter: nullable_string,
              total_tables: { type: 'integer' },
              tables: { type: 'object', additionalProperties: { '$ref': '#/$defs/table' } }
            }
          },
          { '$ref': '#/$defs/table' }
        ]
      }.freeze

      model = {
        type: 'object',
        properties: {
          name: { type: 'string' },
          table_name: nullable_string,
          associations: { type: 'array' },
          validations: { type: 'array' },
          scopes: { type: 'array' },
          relative_path: { type: 'string' },
          tag: { type: 'string' }
        }
      }.freeze

      # +rails_get_model_details+: one model (or non-AR class), or every model keyed by class name.
      MODELS = {
        '$defs': { model: model },
        anyOf: [
          { '$ref': '#/$defs/model', required: ['name'] },
          { type: 'object', additionalProperties: { '$ref': '#/$defs/model' } }
        ]
      }.freeze

      # +rails_get_routes+: routes grouped by controller.
      ROUTES = {
        type: 'object',
        required: %w[total offset controllers],
        properties: {
          total: { type: 'integer' },
          offset: { type: 'integer' },
          controllers: {
            type: 'object',
            additionalProperties: {
              type: 'array',
              items: {
                type: 'object',
                required: %w[verb path],
                properties: {
                  verb: { type: 'string' },
                  path: { type: 'string' },
                  action: { type: 'string' },
                  name: nullable_string,
                  helper: { type: 'string' },
                  required_params: string_list
                }
              }
            }
          }
        }
      }.freeze

      # +rails_get_config+: the +:config+ introspection section.
      CONFIG = {
        type: 'object',
        properties: {
          cache_store: nullable_string,
          session_store: nullable_string,
          queue_adapter: nullable_string,
          cable_adapter: nullable_string,
          timezone: nullable_string,
          timezone_confirmed: { type: %w[boolean null] },
          middleware_stack: string_list,
          initializers: string_list,
          current_attributes: string_list
        }
      }.freeze

      BY_TOOL = {
        'rails_get_schema' => SCHEMA,
        'rails_get_model_details' => MODELS,
        'rails_get_routes' => ROUTES,
        'rails_get_config' => CONFIG
      }.freeze

      class << self
        # @param tool_name [String] MCP tool name
        # @return [Hash, nil] JSON Schema for the tool's JSON answer, or +nil+ when it has none
        def for(tool_name)
          BY_TOOL[tool_name]
        end

        # Validates a JSON payload against the tool's schema with the MCP SDK's own validator.
        #
        # @param tool_name [String] MCP tool name with a registered schema
        # @param payload [Object] JSON-compatible payload (symbol or string keys)
        # @return [void]
        # @raise [MCP::Tool::OutputSchema::ValidationError] when the payload breaks the contract
        # @raise [KeyError] when the tool has no schema
        def validate!(tool_name, payload)
          MCP::Tool::OutputSchema.new(BY_TOOL.fetch(tool_name)).validate_result(JSON.parse(payload.to_json))
        end
      end
    end
  end
end
