# frozen_string_literal: true

module RailsAiBridge
  module Serializers
    module Providers
      # Generates CLAUDE.md optimized for Claude Code.
      # In :compact mode (default), produces ≤150 lines with MCP tool references.
      # In :full mode, delegates to MarkdownSerializer with behavioral rules.
      class ClaudeSerializer < BaseProviderSerializer
        # @param context [Hash] Introspection hash from {Introspector#call}.
        # @param config [RailsAiBridge::Configuration] Bridge configuration.
        def initialize(context, config: RailsAiBridge.configuration)
          super
        end

        # Body of CLAUDE.md under +context_layout = :agents_md+. Claude Code skips AGENTS.md when a
        # CLAUDE.md exists; the documented +@AGENTS.md+ import loads it without a second copy.
        AGENTS_MD_IMPORT = <<~MARKDOWN
          # Claude Code

          @AGENTS.md

          The project context lives in AGENTS.md (imported above), shared with every other assistant.
          Regenerate it with `rails ai:bridge`; write Claude-only notes outside the generated block.
        MARKDOWN

        # @return [String] Markdown written to `CLAUDE.md` by {ContextFileSerializer}.
        def call
          if ContextLayout.agents_md?(@config)
            AGENTS_MD_IMPORT
          elsif @config.context_mode == :full
            MarkdownSerializer.new(context,
                                   header_class: Formatters::Providers::ClaudeHeaderFormatter,
                                   footer_class: Formatters::Providers::ClaudeFooterFormatter).call
          else
            render_compact
          end
        end
      end
    end
  end
end
