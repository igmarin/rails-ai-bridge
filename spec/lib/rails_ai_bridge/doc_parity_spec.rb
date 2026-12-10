# frozen_string_literal: true

require 'spec_helper'

# Guard spec that prevents documentation counts from drifting away from the
# actual constants defined in the codebase. When a tool or introspector is
# added or removed, the corresponding docs must be updated in the same change;
# this spec fails with a clear message until they do.
RSpec.describe 'documentation parity with source constants' do
  let(:readme_path) { File.expand_path('../../../README.md', __dir__) }
  let(:readme_content) { File.read(readme_path) }
  let(:server_json) { JSON.parse(File.read(File.expand_path('../../../server.json', __dir__))) }
  let(:contributing_content) { File.read(File.expand_path('../../../CONTRIBUTING.md', __dir__)) }

  def guide_content
    File.read(File.expand_path('../../../docs/GUIDE.md', __dir__))
  end

  def best_practices_content
    File.read(File.expand_path('../../../docs/BEST_PRACTICES.md', __dir__))
  end

  describe 'MCP tool count' do
    it 'matches the number of tools in README.md' do
      actual_count = RailsAiBridge::Server::TOOLS.size
      # The README comparison table lists the tool count as "N read-only".
      match = readme_content.match(/(\d+)\s+read-only\s+`rails_\*`\s+tools/)

      expect(match).not_to be_nil,
                           'README.md must state the tool count as "N read-only `rails_*` tools"'

      documented_count = match[1].to_i
      expect(documented_count).to eq(actual_count),
                                  "README.md says #{documented_count} tools but " \
                                  "RailsAiBridge::Server::TOOLS has #{actual_count}. " \
                                  'Update README.md to match.'
    end
  end

  describe 'server.json tool count' do
    it 'matches the number of tools in Server::TOOLS' do
      actual_count = RailsAiBridge::Server::TOOLS.size
      match = server_json['description'].match(/(\d+)\s+read-only\s+tools/)

      expect(match).not_to be_nil,
                           'server.json description must state the tool count as "N read-only tools"'

      documented_count = match[1].to_i
      expect(documented_count).to eq(actual_count),
                                  "server.json says #{documented_count} tools but " \
                                  "RailsAiBridge::Server::TOOLS has #{actual_count}. " \
                                  'Update server.json to match.'
    end
  end

  describe 'AGENTS.md tool count' do
    it 'matches the number of tools in Server::TOOLS' do
      actual_count = RailsAiBridge::Server::TOOLS.size
      agents_content = File.read(File.expand_path('../../../AGENTS.md', __dir__))
      match = agents_content.match(/(\d+)\s+built-in MCP tools/)

      expect(match).not_to be_nil,
                           'AGENTS.md must state the tool count as "N built-in MCP tools"'

      documented_count = match[1].to_i
      expect(documented_count).to eq(actual_count),
                                  "AGENTS.md says #{documented_count} tools but " \
                                  "RailsAiBridge::Server::TOOLS has #{actual_count}. " \
                                  'Update AGENTS.md to match.'
    end
  end

  describe 'CONTRIBUTING.md tool count' do
    it 'matches the number of tools in Server::TOOLS' do
      actual_count = RailsAiBridge::Server::TOOLS.size
      counts = contributing_content.scan(/(\d+)\s+built-in MCP tools/).flatten.map(&:to_i)

      expect(counts).not_to be_empty,
                            'CONTRIBUTING.md must state the tool count as "N built-in MCP tools"'

      expect(counts).to all(eq(actual_count)),
                        "CONTRIBUTING.md mentions tool counts #{counts.inspect} but " \
                        "RailsAiBridge::Server::TOOLS has #{actual_count}. " \
                        'Update CONTRIBUTING.md to match.'
    end
  end

  # Reads the "`:<preset>` preset runs **N**" / "`:<preset>` runs **N**" count from AGENTS.md.
  def documented_preset_count(preset)
    agents = File.read(File.expand_path('../../../AGENTS.md', __dir__))
    match = agents.match(/`:#{preset}`(?: preset)? runs \*\*(\d+)\*\*/)
    expect(match).not_to be_nil, "AGENTS.md must state the :#{preset} preset count as \"`:#{preset}` runs **N**\""
    Integer(match[1])
  end

  describe ':full preset introspector count' do
    it 'matches the count documented in AGENTS.md' do
      actual_count = RailsAiBridge::Configuration::PRESETS[:full].size
      expected_count = documented_preset_count(:full)

      expect(actual_count).to eq(expected_count),
                              'RailsAiBridge::Configuration::PRESETS[:full] has ' \
                              "#{actual_count} introspectors but AGENTS.md says #{expected_count}. " \
                              'Update AGENTS.md if the preset changed.'
    end
  end

  describe 'AGENTS.md preset and style claims' do
    let(:agents_content) { File.read(File.expand_path('../../../AGENTS.md', __dir__)) }
    let(:claude_content) { File.read(File.expand_path('../../../CLAUDE.md', __dir__)) }

    it 'keeps CLAUDE.md as a pointer to AGENTS.md' do
      expect(claude_content).to eq("@AGENTS.md\n"),
                                'CLAUDE.md must contain only "@AGENTS.md"; put agent instructions ' \
                                'in AGENTS.md (the single source).'
    end

    it 'keeps GEMINI.md as a pointer to AGENTS.md' do
      gemini_content = File.read(File.expand_path('../../../GEMINI.md', __dir__))
      expect(gemini_content).to eq("@./AGENTS.md\n"),
                                'GEMINI.md must contain only "@./AGENTS.md" (Gemini CLI import); ' \
                                'put agent instructions in AGENTS.md (the single source).'
    end

    it 'does not describe non_ar_models as opt-in-only' do
      expect(RailsAiBridge::Configuration::PRESETS[:full]).to include(:non_ar_models),
                                                              ':full no longer includes non_ar_models; ' \
                                                              'update AGENTS.md wording.'

      expect(agents_content).not_to include('`non_ar_models` not listed in those presets'),
                                    'AGENTS.md must not claim non_ar_models is excluded from ' \
                                    'the presets; it ships in :full.'
      expect(agents_content).not_to include('optional extras such as `database_stats`, `non_ar_models`'),
                                    'AGENTS.md must not list non_ar_models as an optional ' \
                                    'extra; it ships in :full.'
    end

    it 'does not claim the project follows the rubocop-rails-omakase style' do
      expect(agents_content).not_to match(/rubocop[- ]rails[- ]omakase/),
                                    'AGENTS.md must not claim the rubocop-rails-omakase style; ' \
                                    '.rubocop.yml uses its own custom limits.'
    end
  end

  describe 'doctor check count' do
    it 'matches Doctor::CHECKS in README, GUIDE and BEST_PRACTICES' do
      actual_count = RailsAiBridge::Doctor::CHECKS.size
      sources = {
        'README.md' => [readme_content, /from (\d+) checks/],
        'docs/GUIDE.md' => [guide_content, /[Rr]uns? (\d+) (?:diagnostic )?checks/],
        'docs/BEST_PRACTICES.md' => [best_practices_content, /runs (\d+) checks/]
      }

      sources.each do |file, (content, pattern)|
        counts = content.scan(pattern).flatten.map(&:to_i)
        expect(counts).not_to be_empty, "#{file} must state the doctor check count (#{pattern.inspect})"
        expect(counts).to all(eq(actual_count)),
                          "#{file} mentions doctor check counts #{counts.inspect} but " \
                          "RailsAiBridge::Doctor::CHECKS has #{actual_count}. Update #{file} to match."
      end
    end
  end

  describe ':full preset size in GUIDE and BEST_PRACTICES' do
    def full_preset
      RailsAiBridge::Configuration::PRESETS[:full]
    end

    it 'matches the counts documented in both files' do
      counts = guide_content.scan(/Full preset \((\d+) introspectors\)|:full \(all (\d+)\)/).flatten.compact.map(&:to_i)
      counts += best_practices_content.scan(/\| `:full` \| (\d+) \|/).flatten.map(&:to_i)

      expect(counts.size).to eq(3), "expected 2 :full counts in GUIDE.md and 1 in BEST_PRACTICES.md, found #{counts.inspect}"
      expect(counts).to all(eq(full_preset.size)),
                        "docs state :full preset counts #{counts.inspect} but " \
                        "PRESETS[:full] has #{full_preset.size}. Update GUIDE.md and BEST_PRACTICES.md."
    end

    it 'lists every :full introspector in the GUIDE preset tables' do
      section = guide_content[/^### Standard preset.*?(?=^### Enabling the full preset)/m]
      missing = full_preset.reject { |name| section.include?("| `#{name}` |") }

      expect(missing).to be_empty, "GUIDE.md preset tables are missing :full introspectors: #{missing.inspect}"
    end
  end

  describe ':standard preset introspector count' do
    it 'matches the count documented in AGENTS.md' do
      actual_count = RailsAiBridge::Configuration::PRESETS[:standard].size
      expected_count = documented_preset_count(:standard)

      expect(actual_count).to eq(expected_count),
                              'RailsAiBridge::Configuration::PRESETS[:standard] has ' \
                              "#{actual_count} introspectors but AGENTS.md says #{expected_count}. " \
                              'Update AGENTS.md if the preset changed.'
    end
  end
end
