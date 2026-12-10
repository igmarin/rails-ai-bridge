# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    module Providers
      # Generates GitHub Copilot instruction markdown (`.github/copilot-instructions.md` or compact variant).
      # In +:compact+ mode (default), output includes MCP tool reference and Copilot-specific header.
      # In +:full+ mode, delegates to {MarkdownSerializer} with Copilot header and footer formatters.
      class CopilotSerializer < BaseProviderSerializer
        # Static Copilot MCP tool reference returned by {#tool_reference_lines}.
        TOOL_REFERENCE_LINES = [
          '## MCP Tool Reference',
          '',
          'This project has MCP tools for live introspection.',
          'Start with `detail:"summary"`, then drill into specifics — full output is large.',
          '',
          '### Detail levels (schema, routes, models, controllers)',
          '- `summary` — names + counts (default limit: 50)',
          '- `standard` — names + key details (default limit: 15, this is the default)',
          '- `full` — everything including indexes, FKs (default limit: 5)',
          '',
          '### rails_get_schema',
          'Params: `table`, `detail`, `limit`, `offset`, `format`',
          '- `rails_get_schema(detail:"summary")` — all tables with column counts',
          '- `rails_get_schema(table:"users")` — full detail for one table',
          '- `rails_get_schema(detail:"summary", limit:20, offset:40)` — paginate',
          '',
          '### rails_get_model_details',
          'Params: `model`, `detail`',
          '- `rails_get_model_details(detail:"summary")` — list all model names',
          '- `rails_get_model_details(model:"User")` — associations, validations, scopes, enums',
          '',
          '### rails_get_routes',
          'Params: `controller`, `detail`, `limit`, `offset`',
          '- `rails_get_routes(detail:"summary")` — route counts per controller',
          '- `rails_get_routes(controller:"users")` — routes for one controller',
          '',
          '### rails_get_controllers',
          'Params: `controller`, `detail`',
          '- `rails_get_controllers(detail:"summary")` — names + action counts',
          '- `rails_get_controllers(controller:"UsersController")` — actions, filters, params',
          '',
          '### Other tools',
          '- `rails_get_config` — cache store, session, timezone, middleware',
          '- `rails_get_test_info` — test framework, factories/fixtures, CI config',
          '- `rails_get_gems` — notable gems categorized by function',
          '- `rails_get_conventions` — architecture patterns, directory structure',
          '- `rails_search_code(pattern:"regex", file_type:"rb", max_results:20)` — codebase search',
          '',
          '_The same MCP reference also appears under `.github/instructions/rails-mcp-tools.instructions.md` ' \
          'and `.cursor/rules/rails-mcp-tools.mdc` for path-scoped clients._',
          ''
        ].freeze

        # @param context [Hash] The introspection context.
        # @param config [RailsAiBridge::Configuration] The configuration object.
        def initialize(context, config: RailsAiBridge.configuration)
          super
        end

        # @return [String] Markdown for `.github/copilot-instructions.md` (full mode) or compact Copilot context (compact mode).
        def call
          if @config.context_mode == :full
            MarkdownSerializer.new(context,
                                   header_class: Formatters::Providers::CopilotHeaderFormatter,
                                   footer_class: Formatters::Providers::CopilotFooterFormatter).call
          else
            render_compact
          end
        end

        private

        # @return [Array<String>] Header lines with a Copilot-specific title.
        def render_header
          super.tap { |lines| lines[0] = "# #{context[:app_name]} — Copilot Context" }
        end

        # @return [String] Compact Copilot instructions with stack, models, and MCP reference.
        def render_compact = render_instructions_compact

        # @return [Array<String>] notable gems, then a blank line
        def after_stack_lines
          render_notable_gems + ['']
        end

        # @return [Array<String>] compact list of key models
        def models_section_lines
          lines = []
          append_compact_copilot_models_section(lines, context[:models])
          lines
        end

        # Renders Copilot-specific MCP tool reference.
        # @return [Array<String>] Lines for the MCP tool reference.
        def tool_reference_lines = TOOL_REFERENCE_LINES

        # Appends a compact list of key models specific to Copilot.
        # @param lines [Array<String>] The array of lines to append to.
        # @param models [Hash] The models context.
        def append_compact_copilot_models_section(lines, models)
          return unless models.is_a?(Hash) && !models[:error] && models.any?

          schema_tables = context.dig(:schema, :tables) || {}
          migrations    = context[:migrations]
          limit = @config.copilot_compact_model_list_limit.to_i

          lines << "## Models (#{models.size} total)"
          if limit <= 0
            lines << '- _No model names listed here — use `rails_get_model_details(detail:"summary")` for the full list._'
          else
            filtered_models = ContextSummary.models_by_relevance(models, context: context).to_a
            filtered_models.first(limit).each do |name, data|
              assocs     = (data[:associations] || []).first(3).map { |a| "#{a[:type]} :#{a[:name]}" }.join(', ')
              table_name = data[:table_name]
              line = "- **#{name}**"
              line += " — #{assocs}" unless assocs.empty?

              cols = ContextSummary.top_columns(schema_tables[table_name])
              line += " [cols: #{cols.map { |c| "#{c[:name]}:#{c[:type]}" }.join(', ')}]" if cols.any?

              line += ' [recently migrated]' if table_name && ContextSummary.recently_migrated?(table_name, migrations)
              lines << line
            end
            remainder = [filtered_models.size - limit, 0].max
            lines << "- _...#{remainder} more — use `rails_get_model_details(detail:\"summary\")`._" if remainder.positive?
          end
          lines << ''
        end
      end
    end
  end
end
