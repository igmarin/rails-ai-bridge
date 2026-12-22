# frozen_string_literal: true

require 'spec_helper'
require_relative '../../../support/spec_builders'

RSpec.describe RailsAiBridge::Tools::ResolveSkill do
  include ResolvedSkillHelpers

  let(:response) { described_class.call(**params) }
  let(:content)  { response.content.first[:text] }

  def build_resolver(**stubs)
    defaults = { resolve_skill: nil, resolve_agent: nil, list_skills: [], list_agents: [], active_packs: [] }
    instance_double(RailsAiBridge::Registry::Resolver, **defaults, **stubs)
  end

  # ── no manifest ────────────────────────────────────────────────────────────

  describe 'when manifest is missing' do
    let(:params) { { name: 'code-review' } }

    before { allow(RailsAiBridge::Registry).to receive(:build_resolver).and_return(nil) }

    it 'mentions registry manifest' do
      expect(content).to include('registry manifest')
    end

    it 'includes the configured manifest path' do
      expect(content).to include('config/rails_ai_bridge/registry.json')
    end
  end

  # ── skill found ────────────────────────────────────────────────────────────

  describe 'when the skill is found' do
    let(:params)   { { name: 'code-review' } }
    let(:resolver) { build_resolver }
    let(:skill) do
      build_resolved(name: 'code-review', pack: 'rails',
                     path: '/cache/rails/code-review/SKILL.md',
                     content: "# Code Review\n\nReview Rails PRs.")
    end

    before do
      allow(RailsAiBridge::Registry).to receive(:build_resolver).and_return(resolver)
      allow(resolver).to receive(:resolve_skill).with('code-review').and_return(skill)
    end

    it 'includes the skill name as a header' do
      expect(content).to include('# code-review')
    end

    it 'includes the pack name' do
      expect(content).to include('rails')
    end

    it 'includes the full skill content' do
      expect(content).to include(skill.content)
    end
  end

  # ── skill not found ────────────────────────────────────────────────────────

  describe 'when the skill is not found' do
    let(:params)   { { name: 'nonexistent-skill' } }
    let(:resolver) { build_resolver }

    before do
      allow(RailsAiBridge::Registry).to receive(:build_resolver).and_return(resolver)
      allow(resolver).to receive(:resolve_skill).with('nonexistent-skill').and_return(nil)
    end

    it 'mentions the skill name' do
      expect(content).to include('nonexistent-skill')
    end

    it 'suggests using rails_list_registry' do
      expect(content).to include('rails_list_registry')
    end
  end

  # ── agent found ────────────────────────────────────────────────────────────

  describe 'when resolving an agent' do
    let(:params)   { { name: 'tdd-workflow', type: 'agent' } }
    let(:resolver) { build_resolver }
    let(:agent) do
      build_resolved(name: 'tdd-workflow', pack: 'rails',
                     path: '/cache/rails/tdd-workflow/AGENT.md',
                     content: "# TDD Workflow\n\nFull TDD cycle.")
    end

    before do
      allow(RailsAiBridge::Registry).to receive(:build_resolver).and_return(resolver)
      allow(resolver).to receive(:resolve_agent).with('tdd-workflow').and_return(agent)
    end

    it 'includes the agent name as a header' do
      expect(content).to include('# tdd-workflow')
    end

    it 'includes the full agent content' do
      expect(content).to include(agent.content)
    end
  end

  # ── agent not found ────────────────────────────────────────────────────────

  describe 'when the agent is not found' do
    let(:params)   { { name: 'missing-agent', type: 'agent' } }
    let(:resolver) { build_resolver }

    before do
      allow(RailsAiBridge::Registry).to receive(:build_resolver).and_return(resolver)
      allow(resolver).to receive(:resolve_agent).with('missing-agent').and_return(nil)
    end

    it 'mentions the agent name' do
      expect(content).to include('missing-agent')
    end

    it 'suggests using rails_list_registry' do
      expect(content).to include('rails_list_registry')
    end
  end

  # ── pack-pinned resolution ─────────────────────────────────────────────────

  describe 'with pack filter' do
    let(:loaded_pack) do
      instance_double(RailsAiBridge::Registry::LoadedPack,
                      name: 'rails', tile: double(skills: {}, agents: {}, deprecated_skills: {}),
                      base_path: '/cache/rails', priority: 10)
    end

    def summary(name: 'code-review', pack: 'rails', description: 'Review.')
      RailsAiBridge::Registry::SkillSummary.new(name: name, pack: pack, description: description)
    end

    context 'when the skill exists in the requested pack' do
      let(:params)   { { name: 'code-review', pack: 'rails' } }
      let(:resolver) { build_resolver(active_packs: [loaded_pack], list_skills: [summary]) }
      let(:skill) do
        build_resolved(name: 'code-review', pack: 'rails',
                       path: '/cache/rails/code-review/SKILL.md',
                       content: "# Code Review\n\nReview Rails PRs.")
      end

      before do
        allow(RailsAiBridge::Registry).to receive(:build_resolver).and_return(resolver)
        single_resolver = instance_double(RailsAiBridge::Registry::Resolver)
        allow(RailsAiBridge::Registry::Resolver).to receive(:new).with([loaded_pack]).and_return(single_resolver)
        allow(single_resolver).to receive(:resolve_skill).with('code-review').and_return(skill)
      end

      it 'returns the skill content' do
        expect(content).to include(skill.content)
      end
    end

    context 'when the skill is not in the requested pack but exists elsewhere' do
      let(:params)   { { name: 'code-review', pack: 'nonexistent' } }
      let(:resolver) { build_resolver(active_packs: [], list_skills: [summary]) }
      let(:fallback) do
        build_resolved(name: 'code-review', pack: 'rails',
                       path: '/cache/rails/code-review/SKILL.md',
                       content: "# Code Review\n\nReview Rails PRs.")
      end

      before do
        allow(RailsAiBridge::Registry).to receive(:build_resolver).and_return(resolver)
        allow(resolver).to receive(:resolve_skill).with('code-review').and_return(fallback)
      end

      it 'falls back to priority-based resolution and includes the pack name' do
        expect(content).to include('rails')
      end
    end
  end

  # ── pack-pinned deprecation redirects (real resolver) ──────────────────────

  describe 'with pack filter and a deprecated name' do
    let(:params) { { name: 'old-skill', pack: 'rails' } }
    let(:skills) { { rails: { 'old-skill' => 'Stale copy' }, core: { 'old-skill' => 'Core copy' } } }
    let(:redirect) { { 'moved_to' => 'igmarin/core', 'message' => 'Moved.' } }

    let(:root) { Dir.mktmpdir }

    after { FileUtils.remove_entry(root) }

    before do
      packs = [
        real_pack('rails', 10, skills[:rails], 'old-skill' => redirect),
        real_pack('core', 20, skills[:core])
      ]
      allow(RailsAiBridge::Registry).to receive(:build_resolver).and_return(RailsAiBridge::Registry::Resolver.new(packs))
    end

    def real_pack(name, priority, skills, deprecated = {})
      base = File.join(root, name)
      FileUtils.mkdir_p(base)
      entries = skills.to_h do |skill, text|
        File.write(File.join(base, "#{skill}.md"), text)
        [skill, { 'path' => "#{skill}.md" }]
      end
      manifest = { 'name' => "igmarin/#{name}", 'version' => '1.0.0', 'skills' => entries, 'deprecated_skills' => deprecated }
      tile = RailsAiBridge::Registry::TileManifest.from_json(manifest)
      RailsAiBridge::Registry::LoadedPack.new(name: name, tile: tile, base_path: base, priority: priority)
    end

    it 'follows a same-name move instead of returning the stale copy of the pinned pack' do
      expect(content).to include('Core copy', 'was found in pack `core`, not `rails`')
      expect(content).not_to include('Stale copy')
    end

    context 'when the skill was renamed and the old name is in no catalog' do
      let(:redirect) { { 'moved_to' => 'igmarin/core', 'new_name' => 'new-skill', 'message' => 'Renamed.' } }
      let(:skills) { { rails: {}, core: { 'new-skill' => 'Renamed copy' } } }

      it 'follows the rename' do
        expect(content).to include('Renamed copy')
      end
    end

    context 'when the skill was removed with no replacement' do
      let(:redirect) { { 'moved_to' => nil, 'message' => 'Removed.' } }
      let(:skills) { { rails: { 'old-skill' => 'Stale copy' }, core: {} } }

      it 'reports it as not found' do
        expect(content).to include('not found')
      end
    end

    context 'when another pack deprecates a name the pinned pack still serves' do
      let(:params) { { name: 'old-skill', pack: 'core' } }
      let(:redirect) { { 'moved_to' => nil, 'message' => 'Removed.' } }

      it 'returns the pinned pack copy' do
        expect(content).to include('Core copy')
      end
    end
  end

  # ── tool registration ──────────────────────────────────────────────────────

  describe 'tool metadata' do
    it 'has the correct tool name' do
      expect(described_class.tool_name).to eq('rails_resolve_skill')
    end

    it 'is registered in the server TOOLS list' do
      expect(RailsAiBridge::Server::TOOLS).to include(described_class)
    end
  end
end
