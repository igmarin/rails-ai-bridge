# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    # Answers the questions the serializers ask about +config.output.context_layout+.
    #
    # +:per_assistant+ (default) keeps the 5.5 output byte for byte. +:agents_md+ (opt-in) makes
    # AGENTS.md the one full summary:
    #
    # * AGENTS.md is always written when CLAUDE.md is, because CLAUDE.md becomes an +@AGENTS.md+ import.
    # * CLAUDE.md always uses the managed region, so text outside the markers survives.
    # * The always-on summary duplicates (+.cursor/rules/rails-project.mdc+, +.devin/rules/rails-context.md+)
    #   are no longer written: Cursor and Devin read AGENTS.md natively. Copies already on disk are left alone.
    # * +.claude/rules/rails-schema.md+ and +rails-models.md+ get +paths:+ frontmatter.
    # * +context_byte_budget+ caps AGENTS.md, CLAUDE.md and GEMINI.md next to +claude_max_lines+.
    # * With +omit_tool_table_with_mcp+, the MCP tool table becomes a one-paragraph pointer when
    #   +.mcp.json+ exists in the output directory (the file the install generator writes), and the
    #   +rails-mcp-tools+ split rules (Claude, Cursor, Devin, Copilot) are no longer written.
    # * Neither the byte budget nor the tool-table omission applies to +context_mode = :full+ files.
    module ContextLayout
      # MCP config whose presence means the tools describe themselves to the client.
      MCP_CONFIG_FILE = '.mcp.json'

      # Replaces the MCP tool table when {omit_tool_table?} is true.
      MCP_POINTER_LINES = [
        '## MCP Tools',
        '',
        'Live MCP tools are configured for this project (`.mcp.json`) and list their own parameters.',
        'Start with `detail:"summary"`, then drill into one table, model, route or controller.',
        ''
      ].freeze

      class << self
        # @param config [RailsAiBridge::Configuration]
        # @return [Boolean] +true+ under the opt-in +:agents_md+ layout
        def agents_md?(config = RailsAiBridge.configuration)
          config.context_layout == :agents_md
        end

        # @param config [RailsAiBridge::Configuration]
        # @return [Boolean] +true+ when the MCP tool table should be replaced by {MCP_POINTER_LINES}
        def omit_tool_table?(config = RailsAiBridge.configuration)
          return false unless agents_md?(config) && config.omit_tool_table_with_mcp

          File.exist?(File.join(config.output_dir_for(AppScope.current_app), MCP_CONFIG_FILE))
        end

        # The +rails-mcp-tools+ split rules are the tool table again, always on; they go when the table does.
        #
        # @param body [String, nil] rendered MCP tools rule
        # @return [String, nil] +body+, or +nil+ when {omit_tool_table?}
        def mcp_tools_rule(body)
          body unless omit_tool_table?
        end

        # Prefixes Claude Code +paths:+ frontmatter under +:agents_md+ so the rule loads only for
        # matching files (https://code.claude.com/docs/en/memory).
        #
        # @param body [String, nil] rendered rule
        # @param globs [Array<String>] glob patterns relative to the project root
        # @return [String, nil] +body+, unchanged under +:per_assistant+ or when +nil+
        def path_scoped(body, globs)
          return body unless body && agents_md?

          ['---', 'paths:', *globs.map { |glob| "  - \"#{glob}\"" }, '---', '', body].join("\n")
        end

        # Adds +:codex+ (AGENTS.md) when +:claude+ is selected under +:agents_md+, so the import never
        # points at a missing file.
        #
        # @param formats [Array<Symbol>] requested formats
        # @param config [RailsAiBridge::Configuration]
        # @return [Array<Symbol>]
        def formats_for(formats, config = RailsAiBridge.configuration)
          return formats unless agents_md?(config) && formats.include?(:claude)

          formats | [:codex]
        end
      end
    end
  end
end
