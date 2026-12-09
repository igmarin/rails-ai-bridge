# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Serializers::ContextLayout do
  let(:config) { RailsAiBridge.configuration }
  let(:context) { RailsAiBridge.introspect }
  let(:begin_marker) { RailsAiBridge::Serializers::ManagedRegion::BEGIN_MARKER }

  def generate(dir, **options)
    allow(config).to receive(:output_dir_for).and_return(dir)
    RailsAiBridge::Serializers::ContextFileSerializer.new(context, fingerprint: 'a1b2c3d4e5f6', **options).call
  end

  def read(dir, rel) = File.read(File.join(dir, rel))

  def seed(dir, rel, text)
    FileUtils.mkdir_p(File.dirname(File.join(dir, rel)))
    File.write(File.join(dir, rel), text)
  end

  describe 'with the default :per_assistant layout' do
    it 'is off' do
      expect(described_class.agents_md?(config)).to be(false)
      expect(described_class.formats_for(%i[claude])).to eq(%i[claude])
    end

    it 'never omits the tool table, even with .mcp.json and the flag on' do
      Dir.mktmpdir do |dir|
        seed(dir, '.mcp.json', '{}')
        allow(config).to receive_messages(output_dir_for: dir, omit_tool_table_with_mcp: true)

        expect(described_class.omit_tool_table?(config)).to be(false)
      end
    end
  end

  context 'with context_layout = :agents_md' do
    before { allow(config).to receive(:context_layout).and_return(:agents_md) }

    it 'writes AGENTS.md alongside CLAUDE.md so the import resolves' do
      Dir.mktmpdir do |dir|
        written = generate(dir, format: :claude, split_rules: false)[:written]

        expect(written.map { |path| File.basename(path) }).to contain_exactly('CLAUDE.md', 'AGENTS.md')
        expect(read(dir, 'CLAUDE.md')).to include("#{begin_marker}\n").and include("\n@AGENTS.md\n")
        expect(read(dir, 'AGENTS.md')).to include('Every AI assistant on this project reads AGENTS.md')
        expect(read(dir, 'AGENTS.md')).not_to include('## Codex notes')
      end
    end

    it 'keeps hand-written text around the markers across regenerations' do
      Dir.mktmpdir do |dir|
        seed(dir, 'CLAUDE.md', "# House rules\n\nUse tabs.\n\n#{begin_marker}\nold generated body\n" \
                               "<!-- END rails-ai-bridge -->\n\n## Footer the team wrote\n")
        2.times { generate(dir, format: :claude, split_rules: false) }
        claude = read(dir, 'CLAUDE.md')

        expect(claude).to start_with("# House rules\n\nUse tabs.\n\n#{begin_marker}\n")
        expect(claude).to end_with("<!-- END rails-ai-bridge -->\n\n## Footer the team wrote\n")
        expect(claude).not_to include('old generated body')
        expect(claude.scan('@AGENTS.md').size).to eq(1)
      end
    end

    it 'appends the import to a hand-written CLAUDE.md without markers, even when managed_region is off' do
      Dir.mktmpdir do |dir|
        seed(dir, 'CLAUDE.md', "# Our CLAUDE.md\n\nNever touch db/seeds.rb.\n")
        generate(dir, format: :claude, split_rules: false, managed_region: false)

        expect(read(dir, 'CLAUDE.md')).to start_with("# Our CLAUDE.md\n\nNever touch db/seeds.rb.\n\n#{begin_marker}\n")
      end
    end

    # Same as 5.5 regeneration: an unmarked file led by the gem's freshness header is gem output, so it is
    # replaced as a whole. Users who appended lines to a 5.5 CLAUDE.md must move them above the header first.
    it 'replaces an unmarked 5.5 gem-generated CLAUDE.md as a whole' do
      Dir.mktmpdir do |dir|
        old = RailsAiBridge::FreshnessHeader.embed_for(:claude, "# App — AI Context\nold body\n", '2026-01-01T00:00:00Z', 'ffffffffffff')
        seed(dir, 'CLAUDE.md', "#{old}\nline appended by a user\n")
        generate(dir, format: :claude, split_rules: false)

        expect(read(dir, 'CLAUDE.md')).to start_with(begin_marker)
        expect(read(dir, 'CLAUDE.md')).not_to include('old body', 'line appended by a user')
      end
    end

    it 'skips the always-on summary rules Cursor and Devin already get from AGENTS.md' do
      Dir.mktmpdir do |dir|
        written = generate(dir, format: %i[cursor devin])[:written].map { |path| path.delete_prefix("#{dir}/") }

        expect(written).not_to include('.cursor/rules/rails-project.mdc', '.devin/rules/rails-context.md')
        expect(written).to include('.cursor/rules/rails-models.mdc', '.devin/rules/rails-mcp-tools.md')
      end
    end

    it 'scopes the Claude schema and models rules with paths frontmatter' do
      Dir.mktmpdir do |dir|
        generate(dir, format: :claude)

        expect(read(dir, '.claude/rules/rails-schema.md')).to start_with("---\npaths:\n  - \"db/**\"\n")
        expect(read(dir, '.claude/rules/rails-models.md')).to start_with("---\npaths:\n  - \"app/models/**\"\n")
        expect(read(dir, '.claude/rules/rails-mcp-tools.md')).not_to start_with('---')
      end
    end

    it 'caps AGENTS.md and GEMINI.md at context_byte_budget' do
      allow(config).to receive(:context_byte_budget).and_return(2_000)
      Dir.mktmpdir do |dir|
        generate(dir, format: %i[codex gemini], split_rules: false)

        %w[AGENTS.md GEMINI.md].each do |file|
          body = read(dir, file).lines.drop(1).join.chomp # freshness header is not counted
          expect(body.bytesize).to be <= 2_000
          expect(body).to end_with('_Context trimmed. Use MCP tools for full details._')
        end
      end
    end

    describe 'omit_tool_table_with_mcp' do
      before { allow(config).to receive(:omit_tool_table_with_mcp).and_return(true) }

      it 'replaces the tool table with a pointer when .mcp.json exists' do
        Dir.mktmpdir do |dir|
          seed(dir, '.mcp.json', '{}')
          generate(dir, format: %i[codex gemini copilot], split_rules: false)

          %w[AGENTS.md GEMINI.md .github/copilot-instructions.md].each do |file|
            expect(read(dir, file)).to include('Live MCP tools are configured for this project')
            expect(read(dir, file)).not_to include('rails_get_schema(detail:"summary", limit:20, offset:40)')
          end
        end
      end

      it 'drops the always-on rails-mcp-tools split rules and the pointer to them' do
        Dir.mktmpdir do |dir|
          seed(dir, '.mcp.json', '{}')
          written = generate(dir, format: %i[claude cursor devin copilot])[:written].map { |path| path.delete_prefix("#{dir}/") }

          expect(written.grep(/rails-mcp-tools/)).to be_empty
          expect(written).to include('.claude/rules/rails-context.md', '.github/instructions/rails-models.instructions.md')
          expect(read(dir, '.cursor/rules/rails-engineering.mdc')).not_to include('rails-mcp-tools')
        end
      end

      it 'keeps the tool table when no .mcp.json exists' do
        Dir.mktmpdir do |dir|
          generate(dir, format: :gemini, split_rules: false)

          expect(read(dir, 'GEMINI.md')).to include('### Detail levels').and include('| `summary` |')
        end
      end
    end
  end
end
