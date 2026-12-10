# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'generators/rails_ai_bridge/install/profile_resolver'

RSpec.describe RailsAiBridge::Doctor::StaleContextFiles do
  subject(:result) { described_class.new(Rails.application).call }

  let(:config) { RailsAiBridge.configuration }
  let(:fixture_dir) { Dir.mktmpdir('stale-context-fixture-') }

  around do |example|
    original_dir = config.output_dir
    original_region = config.managed_region
    config.output_dir = fixture_dir
    example.run
  ensure
    config.output_dir = original_dir
    config.managed_region = original_region
    FileUtils.rm_rf(fixture_dir)
    RailsAiBridge::ContextProvider.reset!
  end

  def fixture_files
    described_class.files_under(fixture_dir)
  end

  # Commit-time fixture: generated earlier, so every embedded timestamp differs from a new run.
  # Pass the same app as the subject: AppScope.current_app can be left pointing elsewhere by
  # an earlier spec in the same worker, which changes the source fingerprint in every file.
  # Reset first: a context another spec left in ContextProvider (e.g. a stubbed `introspect`)
  # would build the fixture, while the check below introspects fresh.
  # Collect garbage first: a class an earlier spec made with stub_const stays in `descendants`
  # under its name until GC frees it. A GC between the two generations would then drop it from
  # the second one only, and every file listing controllers, models or jobs would read as stale.
  def write_fresh_fixture(format: :all, split_rules: true)
    GC.start
    RailsAiBridge::ContextProvider.reset!
    RailsAiBridge.generate_context(Rails.application, format: format, split_rules: split_rules) unless format == []
    fixture_files.each do |rel|
      path = File.join(fixture_dir, rel)
      File.write(path, File.read(path).gsub(described_class::TIMESTAMP, '2001-01-01T00:00:00Z'))
    end
    RailsAiBridge::ContextProvider.reset!
  end

  def snapshot
    fixture_files.index_with { |rel| File.read(File.join(fixture_dir, rel)) }
  end

  context 'when the files on disk match generation (timestamps aside)' do
    before { write_fresh_fixture }

    it 'is clean' do
      expect(result).to have_attributes(stale: [], missing: [])
      expect(result).to be_clean
    end
  end

  context 'when files are stale or missing' do
    before do
      write_fresh_fixture
      File.write(File.join(fixture_dir, 'CLAUDE.md'), "hand edit\n", mode: 'a')
      File.delete(File.join(fixture_dir, 'GEMINI.md'))
      File.delete(File.join(fixture_dir, '.claude/rules/rails-models.md'))
    end

    it 'lists stale and missing paths relative to the output dir' do
      expect(result.stale).to eq(['CLAUDE.md'])
      expect(result.missing).to eq(['.claude/rules/rails-models.md'])
      expect(result).not_to be_clean
    end

    it 'writes nothing to the output dir' do
      before = snapshot
      result
      expect(snapshot).to eq(before)
    end
  end

  describe 'formats that were never installed (#418)' do
    resolver = RailsAiBridge::Generators::ProfileResolver

    # The generator writes .mcp.json, then calls generate_context with each profile's
    # formats and split_rules. `custom` is interactive; a two-format pick stands in for it.
    {
      'minimal' => [resolver.formats_for('minimal'), resolver.split_rules_for('minimal')],
      'full' => [resolver.formats_for('full'), resolver.split_rules_for('full')],
      'mcp' => [resolver.formats_for('mcp'), resolver.split_rules_for('mcp')],
      'custom (claude + cursor)' => [%i[claude cursor], resolver.split_rules_for('custom')]
    }.each do |profile, (formats, split_rules)|
      it "is clean right after a fresh #{profile} install" do
        File.write(File.join(fixture_dir, '.mcp.json'), "{}\n")
        write_fresh_fixture(format: formats, split_rules: split_rules)

        expect(result).to have_attributes(stale: [], missing: [])
      end
    end

    it "reports an installed format's deleted main file while its split rules are on disk" do
      write_fresh_fixture
      File.delete(File.join(fixture_dir, 'CLAUDE.md'))

      expect(result.missing).to eq(['CLAUDE.md'])
    end

    it 'does not expect split rules for a format installed without them' do
      write_fresh_fixture(format: %i[claude], split_rules: false)

      expect(result).to have_attributes(missing: [], installed: { claude: false })
    end

    it 'does not take a file two formats share as proof that either is installed' do
      original = config.context_layout
      config.context_layout = :agents_md
      write_fresh_fixture(format: %i[codex], split_rules: false)

      expect(result.missing).to be_empty
    ensure
      config.context_layout = original
    end

    it 'counts :codex as installed from AGENTS.md alone, its only main file, without its split rules' do
      original = config.context_layout
      config.context_layout = :agents_md
      write_fresh_fixture(format: %i[codex], split_rules: false)

      expect(result.installed).to eq(codex: false)
    ensure
      config.context_layout = original
    end

    it 'counts :codex as installed from AGENTS.md alone with legacy_agent_files on' do
      original = [config.context_layout, config.legacy_agent_files]
      config.context_layout = :agents_md
      RailsAiBridge.deprecator.silence { config.legacy_agent_files = true }
      write_fresh_fixture(format: %i[codex], split_rules: false)

      expect(result).to have_attributes(missing: [], installed: { codex: false })
    ensure
      config.context_layout, config.legacy_agent_files = original
    end

    it "does not take Codex's .codex/README.md as proof that Claude's split rules are installed" do
      original = [config.context_layout, config.legacy_agent_files]
      config.context_layout = :agents_md
      RailsAiBridge.deprecator.silence { config.legacy_agent_files = true }
      write_fresh_fixture(format: %i[claude], split_rules: false)
      write_fresh_fixture(format: %i[codex], split_rules: true)

      expect(result).to have_attributes(missing: [], installed: { claude: false, codex: true })
    ensure
      config.context_layout, config.legacy_agent_files = original
    end
  end

  it 'does not raise the :devin deprecation from its own per-format generation' do
    write_fresh_fixture
    original = RailsAiBridge.deprecator.behavior
    RailsAiBridge.deprecator.behavior = :raise

    expect { result }.not_to raise_error
  ensure
    RailsAiBridge.deprecator.behavior = original
  end

  it 'reports a changed source fingerprint as stale even though timestamps are masked' do
    write_fresh_fixture
    path = File.join(fixture_dir, 'CLAUDE.md')
    File.write(path, File.read(path).sub(/Source fingerprint: [a-f0-9]{12}/, 'Source fingerprint: 000000000000'))

    expect(result.stale).to eq(['CLAUDE.md'])
  end

  it 'ignores hand-written text outside the managed region' do
    config.managed_region = true
    write_fresh_fixture
    path = File.join(fixture_dir, 'CLAUDE.md')
    File.write(path, "# Team notes\n\n#{File.read(path)}")

    expect(result.stale).to be_empty
  end

  it 'is clean for :agents_md + omit_tool_table_with_mcp when .mcp.json exists' do
    original = [config.context_layout, config.omit_tool_table_with_mcp]
    config.context_layout = :agents_md
    config.omit_tool_table_with_mcp = true
    File.write(File.join(fixture_dir, '.mcp.json'), "{}\n")
    write_fresh_fixture

    expect(fixture_files.grep(/rails-mcp-tools/)).to be_empty
    expect(result).to have_attributes(stale: [], missing: [])
  ensure
    config.context_layout, config.omit_tool_table_with_mcp = original
  end

  it 'masks ISO 8601 and code_intelligence index mtimes, not plain dates' do
    masked = ['2026-12-09T20:27:57Z', '2026-12-09T12:00:00.000-08:00', '2026-12-09 12:00:00 UTC']
    expect(masked.map { |time| time.gsub(described_class::TIMESTAMP, '') }).to all(be_empty)
    expect('2026-12-09'.gsub(described_class::TIMESTAMP, '')).to eq('2026-12-09')
  end

  it 'restores output_dir when generation raises' do
    allow(RailsAiBridge).to receive(:generate_context).and_raise(RuntimeError, 'boom')

    expect { result }.to raise_error(RuntimeError, 'boom')
    expect(config.output_dir).to eq(fixture_dir)
  end
end
