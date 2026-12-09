# frozen_string_literal: true

require 'json'

module RailsAiBridge
  module Generators
    # Builds per-client MCP config files that register the +rails-ai-bridge+ stdio server, merging into
    # whatever the file already holds. Only our server entry is touched; every other key survives.
    #
    # Formats (checked 2026-12-09):
    # * Cursor: +.cursor/mcp.json+, +mcpServers+, +type: "stdio"+ — https://docs.grok.com/build/agents-window/mcp
    # * VS Code: +.vscode/mcp.json+, +servers+, +type: "stdio"+ — https://code.visualstudio.com/docs/copilot/reference/mcp-configuration
    # * Codex: +.codex/config.toml+, +[mcp_servers.<name>]+ (trusted projects) — https://learn.chatgpt.com/docs/extend/mcp?surface=cli
    # * Gemini CLI: +.gemini/settings.json+, +mcpServers+ — https://geminicli.com/docs/tools/mcp-server
    module McpClientConfig
      SERVER_NAME = 'rails-ai-bridge'
      COMMAND = 'bundle'
      ARGS = %w[exec rails ai:serve].freeze

      # client => [path, top-level key, extra entry fields]; Codex is TOML and has no key.
      CLIENTS = {
        'cursor' => ['.cursor/mcp.json', 'mcpServers', { 'type' => 'stdio' }],
        'vscode' => ['.vscode/mcp.json', 'servers', { 'type' => 'stdio' }],
        'codex' => ['.codex/config.toml', nil, {}],
        'gemini' => ['.gemini/settings.json', 'mcpServers', {}]
      }.freeze

      class << self
        # @param names [Array<String>, nil] client names from the CLI; commas split, +all+ expands
        # @return [Array<String>] known client names, in input order
        # @raise [ArgumentError] when a name is not in {CLIENTS}
        def clients(names)
          list = Array(names).flat_map { |name| name.to_s.downcase.split(',') }.map(&:strip).reject(&:empty?)
          return CLIENTS.keys if list.include?('all')

          validate!(list)
          list.uniq
        end

        # @param client [String] key of {CLIENTS}
        # @return [String] project-relative path of the client's config file
        def path_for(client) = CLIENTS.fetch(client).first

        # @param client [String] key of {CLIENTS}
        # @param existing [String, nil] current file content
        # @return [String, nil] merged content, or +nil+ when +existing+ cannot be merged safely
        #   (JSON with comments, or an unexpected shape); the caller must then leave the file alone
        def merge(client, existing)
          _path, key, extra = CLIENTS.fetch(client)
          key ? merge_json(existing, key, extra) : TomlTable.merge(existing)
        end

        # @param current [Hash, nil] our entry as the user left it
        # @param extra [Hash] client-specific fields
        # @return [Hash] +current+ with command, args and +extra+ applied; user keys such as +env+ kept
        def server_entry(current, extra)
          current.to_h.merge(extra, 'command' => COMMAND, 'args' => ARGS)
        end

        private

        def validate!(list)
          valid = CLIENTS.keys
          unknown = list - valid
          raise ArgumentError, "Unknown MCP client(s): #{unknown.join(', ')}. Valid: #{valid.join(', ')}, all." if unknown.any?
        end

        def merge_json(existing, key, extra)
          data = parse_json(existing)
          servers = data[key] ||= {} if data.is_a?(Hash)
          return unless servers.is_a?(Hash)

          servers[SERVER_NAME] = server_entry(servers[SERVER_NAME], extra)
          "#{JSON.pretty_generate(data)}\n"
        end

        # @return [Object, nil] parsed JSON, +{}+ for an empty file, +nil+ when unparseable (e.g. JSONC)
        def parse_json(existing)
          existing.to_s.strip.empty? ? {} : JSON.parse(existing)
        rescue JSON::ParserError
          nil
        end
      end

      # Line-level edit of our +[mcp_servers.rails-ai-bridge]+ table in Codex's config.toml, without a
      # TOML dependency. Absent: the table is appended. Present: only its +command+ and +args+ lines are
      # replaced (single-line values, as this generator writes them); other keys in it, its subtables
      # such as +.env+, and the rest of the file are kept as written.
      module TomlTable
        # Our table header, bare or quoted name, optional trailing comment.
        HEADER = /\A\s*\[\s*mcp_servers\s*\.\s*(?:rails-ai-bridge|"rails-ai-bridge")\s*\]\s*(?:#.*)?\z/
        ANY_HEADER = /\A\s*\[/
        OWNED_KEY = /\A\s*(?:command|args)\s*=/
        OWNED_LINES = ["command = \"#{COMMAND}\"", "args = #{JSON.generate(ARGS).gsub(',', ', ')}"].freeze

        class << self
          # @param existing [String, nil] current config.toml content
          # @return [String] content with our table present exactly once
          def merge(existing)
            "#{edit(existing.to_s.lines.map(&:chomp)).join("\n")}\n"
          end

          private

          def edit(lines)
            start = lines.index { |line| HEADER.match?(line) }
            start ? replace(lines, start) : append(lines)
          end

          def replace(lines, start)
            body_start = start + 1
            last = lines.size
            stop = (body_start...last).find { |idx| ANY_HEADER.match?(lines[idx]) } || last
            [*lines[0..start], *OWNED_LINES, *lines[body_start...stop].grep_v(OWNED_KEY), *lines[stop..]]
          end

          def append(lines)
            table = ["[mcp_servers.#{SERVER_NAME}]", *OWNED_LINES]
            lines.pop while lines.last&.strip&.empty?
            lines.empty? ? table : [*lines, '', *table]
          end
        end
      end
    end
  end
end
