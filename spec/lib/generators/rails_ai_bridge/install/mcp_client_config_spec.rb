# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'generators/rails_ai_bridge/install/mcp_client_config'

RSpec.describe RailsAiBridge::Generators::McpClientConfig do
  let(:server) { { 'command' => 'bundle', 'args' => %w[exec rails ai:serve] } }

  describe '.clients' do
    it 'accepts space- or comma-separated names and "all"' do
      expect(described_class.clients(%w[cursor,gemini codex])).to eq(%w[cursor gemini codex])
      expect(described_class.clients(['all'])).to eq(%w[cursor codex gemini])
      expect(described_class.clients(nil)).to eq([])
    end

    it 'rejects unknown clients with the valid list' do
      expect { described_class.clients(%w[zed]) }.to raise_error(ArgumentError, /zed.*cursor, codex, gemini/)
    end

    it 'rejects vscode: VS Code reads the root .mcp.json' do
      expect { described_class.clients(%w[vscode]) }.to raise_error(ArgumentError, /vscode/)
    end
  end

  describe '.merge for JSON clients' do
    it 'creates each file with the client-specific key' do
      expect(JSON.parse(described_class.merge('cursor', nil))).to eq('mcpServers' => { 'rails-ai-bridge' => server.merge('type' => 'stdio') })
      expect(JSON.parse(described_class.merge('gemini', nil))).to eq('mcpServers' => { 'rails-ai-bridge' => server })
    end

    it 'keeps user keys, other servers, and extra keys on our entry' do
      existing = JSON.generate(
        'inputs' => [{ 'id' => 'token', 'type' => 'promptString' }],
        'mcpServers' => { 'github' => { 'type' => 'http', 'url' => 'https://example.test/mcp' },
                          'rails-ai-bridge' => { 'command' => 'old', 'env' => { 'RAILS_ENV' => 'development' } } }
      )
      merged = JSON.parse(described_class.merge('cursor', existing))

      expect(merged['inputs']).to eq([{ 'id' => 'token', 'type' => 'promptString' }])
      expect(merged['mcpServers']['github']).to eq('type' => 'http', 'url' => 'https://example.test/mcp')
      expect(merged['mcpServers']['rails-ai-bridge']).to eq(server.merge('type' => 'stdio', 'env' => { 'RAILS_ENV' => 'development' }))
    end

    it 'keeps unrelated Gemini settings' do
      merged = JSON.parse(described_class.merge('gemini', '{"theme":"GitHub","context":{"fileName":["AGENTS.md"]}}'))

      expect(merged).to include('theme' => 'GitHub', 'context' => { 'fileName' => ['AGENTS.md'] })
    end

    it 'returns nil (never overwrites) for JSONC or non-object content' do
      expect(described_class.merge('cursor', "{\n  // my servers\n  \"mcpServers\": {}\n}\n")).to be_nil
      expect(described_class.merge('cursor', '[]')).to be_nil
      expect(described_class.merge('cursor', '{"mcpServers": []}')).to be_nil
    end

    it 'is idempotent' do
      once = described_class.merge('cursor', nil)
      expect(described_class.merge('cursor', once)).to eq(once)
    end
  end

  describe '.merge for Codex TOML' do
    let(:table) { "[mcp_servers.rails-ai-bridge]\ncommand = \"bundle\"\nargs = [\"exec\", \"rails\", \"ai:serve\"]\n" }

    it 'creates the table' do
      expect(described_class.merge('codex', nil)).to eq(table)
    end

    it 'appends to a file with root keys and other servers, keeping them' do
      existing = "model = \"o4\"\n\n[mcp_servers.context7]\ncommand = \"npx\"\n"

      expect(described_class.merge('codex', existing)).to eq("#{existing}\n#{table}")
    end

    it 'replaces command and args in our table only, keeping user keys and subtables' do
      existing = "model = \"o4\"\n\n[mcp_servers.rails-ai-bridge]\ncommand = \"old\"\nargs = [\"x\"]\ncwd = \"/app\"\n\n" \
                 "[mcp_servers.rails-ai-bridge.env]\nRAILS_ENV = \"development\"\n\n[mcp_servers.other]\ncommand = \"other\"\n"
      merged = described_class.merge('codex', existing)

      expect(merged).to eq("model = \"o4\"\n\n[mcp_servers.rails-ai-bridge]\ncommand = \"bundle\"\n" \
                           "args = [\"exec\", \"rails\", \"ai:serve\"]\ncwd = \"/app\"\n\n" \
                           "[mcp_servers.rails-ai-bridge.env]\nRAILS_ENV = \"development\"\n\n[mcp_servers.other]\ncommand = \"other\"\n")
    end

    it 'leaves exactly one table after a rerun' do
      twice = described_class.merge('codex', described_class.merge('codex', 'model = "o4"'))

      expect(twice.scan('[mcp_servers.rails-ai-bridge]').size).to eq(1)
      expect(twice).to start_with("model = \"o4\"\n")
    end

    # Never write invalid TOML (a duplicate key, orphaned array lines): leave the file for the user.
    it 'returns nil when our server is defined some other way (inline table or dotted key)' do
      expect(described_class.merge('codex', "[mcp_servers]\nrails-ai-bridge = { command = \"x\" }\n")).to be_nil
      expect(described_class.merge('codex', "mcp_servers.rails-ai-bridge.command = \"x\"\n")).to be_nil
    end

    it 'returns nil when our command or args spans several lines' do
      expect(described_class.merge('codex', "[mcp_servers.rails-ai-bridge]\nargs = [\n  \"exec\",\n]\n")).to be_nil
      expect(described_class.merge('codex', "[mcp_servers.rails-ai-bridge]\ncommand = \"\"\"\nbundle\"\"\"\n")).to be_nil
    end

    it 'recognises a quoted table name' do
      existing = "[mcp_servers.\"rails-ai-bridge\"]\ncommand = \"old\"\n"

      expect(described_class.merge('codex', existing)).to eq("[mcp_servers.\"rails-ai-bridge\"]\ncommand = \"bundle\"\n" \
                                                             "args = [\"exec\", \"rails\", \"ai:serve\"]\n")
    end
  end
end
