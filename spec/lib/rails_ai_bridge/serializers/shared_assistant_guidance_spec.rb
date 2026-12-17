# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Serializers::SharedAssistantGuidance do
  describe '.anti_hallucination_rules_enabled? (deprecated)' do
    it 'returns the config flag and warns' do
      allow(RailsAiBridge.deprecator).to receive(:warn)

      expect(described_class.anti_hallucination_rules_enabled?)
        .to eq(RailsAiBridge.configuration.anti_hallucination_rules)
      expect(RailsAiBridge.deprecator).to have_received(:warn).with(/anti_hallucination_rules_enabled\? is deprecated/)
    end
  end

  describe '.read_assistant_overrides' do
    it 'returns nil when overrides file does not exist' do
      Dir.mktmpdir do |dir|
        allow(Rails.application).to receive(:root).and_return(Pathname.new(dir))
        expect(described_class.read_assistant_overrides).to be_nil
      end
    end

    it 'returns trimmed body when overrides file exists' do
      Dir.mktmpdir do |dir|
        allow(Rails.application).to receive(:root).and_return(Pathname.new(dir))
        sub = File.join(dir, 'config', 'rails_ai_bridge')
        FileUtils.mkdir_p(sub)
        File.write(File.join(sub, 'overrides.md'), "  # Team rule\n\nKeep this.  \n")

        expect(described_class.read_assistant_overrides).to eq("# Team rule\n\nKeep this.")
      end
    end

    it 'returns nil when stub omit-merge line is still present' do
      Dir.mktmpdir do |dir|
        allow(Rails.application).to receive(:root).and_return(Pathname.new(dir))
        sub = File.join(dir, 'config', 'rails_ai_bridge')
        FileUtils.mkdir_p(sub)
        File.write(File.join(sub, 'overrides.md'), "<!-- rails-ai-bridge:omit-merge -->\n\n# Noise\n")

        expect(described_class.read_assistant_overrides).to be_nil
      end
    end
  end

  describe '.repo_specific_guidance_section_lines' do
    it 'is empty without overrides' do
      Dir.mktmpdir do |dir|
        allow(Rails.application).to receive(:root).and_return(Pathname.new(dir))
        expect(described_class.repo_specific_guidance_section_lines).to eq([])
      end
    end

    it 'includes heading and body when overrides exist' do
      Dir.mktmpdir do |dir|
        allow(Rails.application).to receive(:root).and_return(Pathname.new(dir))
        sub = File.join(dir, 'config', 'rails_ai_bridge')
        FileUtils.mkdir_p(sub)
        File.write(File.join(sub, 'overrides.md'), 'Only use read replicas for X.')

        lines = described_class.repo_specific_guidance_section_lines
        expect(lines.first).to eq('## Repo-specific guidance')
        expect(lines).to include('Only use read replicas for X.')
      end
    end
  end

  describe '.anti_hallucination_rules_lines' do
    around do |example|
      original = RailsAiBridge.configuration.anti_hallucination_rules
      example.run
    ensure
      RailsAiBridge.configuration.anti_hallucination_rules = original
    end

    it 'includes the six shared rules when the flag is on' do
      RailsAiBridge.configuration.anti_hallucination_rules = true
      md = described_class.anti_hallucination_rules_lines.join("\n")

      expect(md).to include('## Anti-hallucination')
      expect(md).to include('Verify a column, association, route, helper, or gem')
      expect(md).to include('[ASSUMPTION]` so a reviewer can check them')
      expect(md).to include('this app may differ from Rails defaults')
      expect(md).to include('inheritance chain')
      expect(md).to include('Treat empty tool output as a finding')
      expect(md).to include('Re-query after writes')
    end

    it 'returns no lines when the flag is off' do
      RailsAiBridge.configuration.anti_hallucination_rules = false
      expect(described_class.anti_hallucination_rules_lines).to eq([])
    end
  end

  describe '.performance_security_and_rails_examples_lines' do
    it 'includes baseline and Rails pattern examples' do
      lines = described_class.performance_security_and_rails_examples_lines.join("\n")
      expect(lines).to include('Performance & security (baseline)')
      expect(lines).to include('find_each')
    end
  end

  describe '.compact_engineering_rules_lines' do
    it 'includes the anti-hallucination block when the flag is on' do
      md = described_class.compact_engineering_rules_lines.join("\n")
      expect(md).to include('## Anti-hallucination')
      expect(md).to include('[ASSUMPTION]')
      expect(md).to include('## Engineering rules (read first)')
    end

    it 'omits the anti-hallucination block when the flag is off' do
      original = RailsAiBridge.configuration.anti_hallucination_rules
      RailsAiBridge.configuration.anti_hallucination_rules = false
      md = described_class.compact_engineering_rules_lines.join("\n")
      expect(md).not_to include('[ASSUMPTION]')
      expect(md).to include('## Engineering rules (read first)')
    ensure
      RailsAiBridge.configuration.anti_hallucination_rules = original
    end
  end

  describe '.cursor_engineering_mdc_body_lines' do
    it 'includes the anti-hallucination block when the flag is on' do
      md = described_class.cursor_engineering_mdc_body_lines.join("\n")
      expect(md).to include('## Anti-hallucination')
      expect(md).to include('[ASSUMPTION]')
      expect(md).to include('# Engineering essentials')
    end

    it 'omits the anti-hallucination block when the flag is off' do
      original = RailsAiBridge.configuration.anti_hallucination_rules
      RailsAiBridge.configuration.anti_hallucination_rules = false
      md = described_class.cursor_engineering_mdc_body_lines.join("\n")
      expect(md).not_to include('[ASSUMPTION]')
      expect(md).to include('# Engineering essentials')
    ensure
      RailsAiBridge.configuration.anti_hallucination_rules = original
    end
  end

  describe '.compact_engineering_rules_footer_lines' do
    let(:base_ctx) { { tests: { framework: 'rspec' } } }

    it 'starts with the default rules heading and omits architecture without conventions' do
      lines = described_class.compact_engineering_rules_footer_lines(base_ctx, include_anti_hallucination: false)
      expect(lines.first).to eq('## Rules')
      expect(lines.join("\n")).not_to include('Match Architecture')
    end

    it 'includes standard bullets, test command, rubocop, and regeneration trailer' do
      md = described_class.compact_engineering_rules_footer_lines(
        base_ctx,
        include_anti_hallucination: false
      ).join("\n")
      expect(md).to include('- **Conventions:** Follow the patterns listed in this document')
      expect(md).to include('- **Schema:** Take column names, types, and relationships from the schema')
      expect(md).not_to match(/\b(Always|Strictly|definitive|must)\b/)
      expect(md).to include('Run `bundle exec rspec` after changes, and `bundle exec rubocop` if the project uses RuboCop')
      expect(md).to include('---')
      expect(md).to include('_This context file is auto-generated. Run `rails ai:bridge` to regenerate._')
    end

    it 'appends a Match Architecture bullet when architecture conventions are present' do
      ctx = base_ctx.merge(conventions: { architecture: %w[layered hexagonal] })
      md = described_class.compact_engineering_rules_footer_lines(ctx).join("\n")
      expect(md).to include(
        "- **Match Architecture:** Align with the project's architectural style (layered, hexagonal)."
      )
    end

    it 'honors a custom rules_heading keyword' do
      lines = described_class.compact_engineering_rules_footer_lines(
        base_ctx,
        rules_heading: '## Custom heading',
        include_anti_hallucination: false
      )
      expect(lines.first).to eq('## Custom heading')
    end

    it 'includes the anti-hallucination block by default' do
      md = described_class.compact_engineering_rules_footer_lines(base_ctx).join("\n")
      expect(md).to include('[ASSUMPTION]')
      expect(md).to include('## Anti-hallucination')
    end

    it 'omits the anti-hallucination block when include_anti_hallucination is false' do
      md = described_class.compact_engineering_rules_footer_lines(
        base_ctx,
        include_anti_hallucination: false
      ).join("\n")
      expect(md).not_to include('[ASSUMPTION]')
    end
  end

  describe '.claude_full_footer_lines' do
    let(:base_ctx) { { tests: { framework: 'rspec' } } }

    it 'returns markdown lines for the Claude full-mode footer' do
      md = described_class.claude_full_footer_lines(base_ctx).join("\n")
      expect(md).to eq(<<~MD.chomp)
        ## Behavioral Rules

        When working in this codebase:
        - Follow existing patterns and conventions detected above
        - Use the database schema as the source of truth for column names and types
        - Respect existing associations and validations when modifying models
        - Run `bundle exec rspec` after making changes to verify correctness

        ---
        _This context file is auto-generated. Run `rails ai:bridge` to regenerate._
      MD
    end
  end
end
