# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    module Providers
      # Generates OpenAI Codex project guidance as Markdown suitable for +AGENTS.md+.
      #
      # In +:compact+ mode (default), output is bounded and MCP-focused. In +:full+ mode,
      # delegates to {MarkdownSerializer} with Codex-oriented header and footer formatters injected
      # via constructor arguments.
      #
      # @since 0.8.0
      class CodexSerializer < BaseProviderSerializer
        # @param context [Hash] Introspection hash from {Introspector#call} (e.g. +:app_name+, +:schema+, +:models+).
        # @param config [RailsAiBridge::Configuration] Bridge configuration (+context_mode+, limits, etc.).
        def initialize(context, config: RailsAiBridge.configuration)
          super
        end

        # @return [String] Markdown written to `AGENTS.md` by {ContextFileSerializer}.
        def call
          if @config.context_mode == :full
            MarkdownSerializer.new(context,
                                   header_class: Formatters::Providers::CodexHeaderFormatter,
                                   footer_class: Formatters::Providers::CodexFooterFormatter).call
          else
            render_compact
          end
        end

        private

        # Renders the compact version of the Codex context file.
        #
        # @return [String] The generated content.
        def render_compact = render_instructions_compact

        TOOL_REFERENCE_LINES = [
          '## MCP tool reference',
          '- `rails_get_schema(detail:"summary")` to inspect tables first.',
          '- `rails_get_model_details(model:"User")` for model-level detail.',
          '- `rails_get_routes(detail:"summary")` before editing controllers or endpoints.',
          '- `rails_get_controllers(controller:"UsersController")` for filters and params.',
          '- `rails_get_config` and `rails_get_conventions` for stack decisions.',
          '- `rails_search_code(pattern:"regex", file_type:"rb", max_results:20)` for targeted searches.',
          ''
        ].freeze
        # Layout-specific wording. Under +:agents_md+ every assistant reads this file, so the
        # Codex-only lines go.
        LAYOUT_TEXT = {
          per_assistant: {
            intro: 'Codex reads AGENTS.md before starting work in this repository.',
            notes: ['## Codex notes', '- This repository also includes `.mcp.json` for MCP client setup.', ''].freeze
          }.freeze,
          agents_md: {
            intro: 'Every AI assistant on this project reads AGENTS.md (Claude Code through the `@AGENTS.md` import in CLAUDE.md).',
            notes: [].freeze
          }.freeze
        }.freeze
        private_constant :TOOL_REFERENCE_LINES, :LAYOUT_TEXT

        # @return [Hash] wording for the configured layout
        def layout_text
          LAYOUT_TEXT.fetch(@config.context_layout)
        end

        # @return [Array<String>] who reads this file, then a blank line
        def instructions_intro_lines
          [layout_text[:intro], '']
        end

        # @return [Array<String>] the Codex working agreements
        def after_stack_lines
          [
            '## Working agreements',
            '- Prefer the MCP tools over guessing the Rails structure.',
            '- Start with `detail:"summary"`, then drill into specifics.',
            "- Run #{ContextSummary.test_command_reference(context)} after behavior changes.",
            '- Run `bundle exec rubocop --parallel` before finishing substantial code changes.',
            ''
          ]
        end

        # Codex lists models before the architecture section.
        #
        # @return [Array<String>]
        def models_and_architecture_lines
          models_section_lines + render_architecture
        end

        # @return [Array<String>] MCP tool bullets
        def tool_reference_lines
          TOOL_REFERENCE_LINES
        end

        # @return [Array<String>] Codex-only notes; empty when the file is shared by every assistant
        def closing_lines
          layout_text[:notes]
        end

        # The shared AGENTS.md gets the same line cap and byte budget as the other compact files;
        # the 5.5 Codex output stays uncapped.
        #
        # @param lines [Array<String>]
        # @return [String]
        def finish_instructions(lines)
          (ContextLayout.agents_md?(@config) ? line_enforcer.enforce(lines) : lines).join("\n")
        end

        # Compact list of key models specific to Codex.
        #
        # @return [Array<String>]
        def models_section_lines
          lines = []
          append_compact_codex_models_section(lines, context[:models])
          lines
        end

        # Appends a compact list of key models specific to Codex.
        #
        # @param lines [Array<String>] The array of lines to append to.
        # @param models [Hash] The models context.
        def append_compact_codex_models_section(lines, models)
          lines << '## Key models'
          unless models.is_a?(Hash) && !models[:error] && models.any?
            lines << '- Use `rails_get_model_details(detail:"summary")` to discover models.'
            lines << ''
            return
          end

          schema_tables = context.dig(:schema, :tables) || {}
          migrations    = context[:migrations]
          limit = @config.codex_compact_model_list_limit.to_i

          if limit <= 0
            lines << '- _Use `rails_get_model_details(detail:"summary")` for names — not listed here to save context._'
          else
            filtered_models = ContextSummary.models_by_relevance(models, context: context).to_a
            filtered_models.first(limit).each do |name, data|
              assocs     = (data[:associations] || []).first(2).map { |a| "#{a[:type]} :#{a[:name]}" }.join(', ')
              table_name = data[:table_name]
              line = "- #{name}"
              line += " — #{assocs}" unless assocs.empty?

              cols = ContextSummary.top_columns(schema_tables[table_name])
              line += " [cols: #{cols.map { |c| "#{c[:name]}:#{c[:type]}" }.join(', ')}]" if cols.any?

              line += ' [recently migrated]' if table_name && ContextSummary.recently_migrated?(table_name, migrations)
              lines << line
            end
            remainder = filtered_models.size - limit
            lines << "- ...#{remainder} more — `rails_get_model_details(detail:\"summary\")`." if remainder.positive?
          end
          lines << ''
        end
      end
    end
  end
end
