# frozen_string_literal: true

module RailsAiBridge
  module Tools
    # MCP tool returning database schema tables, columns, indexes, and foreign keys.
    class GetSchema < BaseTool
      tool_name 'rails_get_schema'
      description 'Get the database schema for the Rails app including tables, columns, indexes, and foreign keys. ' \
                  'Facts are tagged [VERIFIED] from a live ActiveRecord connection or [INFERRED] from a static schema parse. ' \
                  'Optionally filter by table name. Supports detail levels and pagination for large schemas.'

      input_schema(
        properties: {
          table: {
            type: 'string',
            description: 'Specific table name for full detail. Omit for overview.'
          },
          detail: {
            type: 'string',
            enum: %w[summary standard full],
            description: 'Detail level. summary: table names + column counts (default). standard: table names + column names/types. ' \
                         'full: everything including indexes, FKs, comments.'
          },
          limit: {
            type: 'integer',
            description: 'Max tables to return when listing. Default: 50 for summary, 15 for standard, 5 for full.'
          },
          offset: {
            type: 'integer',
            description: 'Skip this many tables for pagination. Default: 0.'
          },
          format: {
            type: 'string',
            enum: %w[json markdown],
            description: 'Output format. Default: markdown.'
          }
        }
      )

      annotations(
        read_only_hint: true,
        destructive_hint: false,
        idempotent_hint: true,
        open_world_hint: false
      )

      # @param table [String, nil] when set, return full detail for that table only
      # @param detail [String] +summary+, +standard+, or +full+
      # @param limit [Integer, nil] max tables (or rows) depending on formatter defaults
      # @param offset [Integer] pagination offset for table listings
      # @param format [String] +markdown+ or +json+
      # @param _server_context [Object, nil] reserved for MCP transport metadata (unused)
      # @return [MCP::Tool::Response] schema markdown/JSON or an error message
      def self.call(table: nil, detail: 'summary', limit: nil, offset: 0, format: 'markdown', _server_context: nil)
        schema = cached_section(:schema)
        return text_response('Schema introspection not available. Add :schema to introspectors.') unless schema
        return text_response("Schema introspection not available: #{schema[:error]}") if schema[:error]

        formatter = ResponseFormatter.new(schema, table: table, detail: detail, limit: limit, offset: offset,
                                                  format: format)
        return text_response(formatter.table_not_found_message) if formatter.table_not_found?

        payload = formatter.json_payload
        payload ? json_response(payload) : text_response(formatter.format)
      end

      # @private
      # Delegates to schema formatters for table-specific or listing output.
      class ResponseFormatter
        def initialize(schema, table:, detail:, limit:, offset:, format:)
          @schema = schema
          @table = table
          @detail = detail
          @limit = limit
          @offset = offset
          @format = format
          @tables = @schema[:tables] || {}
        end

        def table_not_found?
          @table && !@tables.key?(@table)
        end

        def table_not_found_message
          "Table '#{@table}' not found. Available: #{@tables.keys.sort.join(', ')}"
        end

        def format
          payload = json_payload
          return payload.to_json if payload

          @table ? format_single_table : format_all_tables
        end

        # @return [Hash, nil] the JSON answer (one table, or the whole schema at +detail: "full"+);
        #   +nil+ when the answer is markdown (any +format+ other than json, or a json listing below full)
        def json_payload
          return unless @format == 'json'
          return @tables[@table] if @table

          @schema if @detail == 'full'
        end

        private

        def format_single_table
          Schema::TableFormatter.new(name: @table, data: @tables[@table], source: schema_source).call
        end

        def format_all_tables
          total = @tables.size
          offset = [@offset.to_i, 0].max

          formatter_class, default_limit = case @detail
                                           when 'summary' then [Schema::SummaryFormatter, 50]
                                           when 'full'    then [Schema::FullFormatter, 5]
                                           else [Schema::StandardFormatter, 15]
                                           end

          formatter_class.new(tables: @tables, total: total, limit: @limit || default_limit, offset: offset,
                              source: schema_source).call
        end

        def schema_source
          return @schema[:source] if @schema.key?(:source)

          adapter = @schema[:adapter].to_s
          return :static if adapter == 'static_parse'
          return :live if adapter.present?

          nil
        end
      end
    end
  end
end
