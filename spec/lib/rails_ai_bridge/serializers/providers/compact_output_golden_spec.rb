# frozen_string_literal: true

require 'spec_helper'

# Golden files for the Codex and Copilot compact output, captured from main before the two
# serializers moved onto the shared template in BaseProviderSerializer. They must stay byte-identical.
# Regenerate on purpose with `UPDATE_GOLDEN=1 bundle exec rspec <this file>`, then `git add -f spec/fixtures/golden`.
RSpec.describe 'Codex and Copilot compact output golden files' do
  let(:golden_dir) { File.expand_path('../../../../fixtures/golden/providers', __dir__) }
  let(:config) { RailsAiBridge::Configuration.new }

  let(:context) do
    {
      app_name: 'Shop', rails_version: '8.0.0', ruby_version: '3.3.0', environment: 'development',
      generated_at: '2026-01-01T00:00:00Z',
      schema: { adapter: 'postgresql', total_tables: 2,
                tables: { 'users' => { columns: [{ name: 'id', type: 'integer' }, { name: 'email', type: 'string' }],
                                       primary_key: 'id' },
                          'orders' => { columns: [{ name: 'id', type: 'integer' }, { name: 'user_id', type: 'integer' },
                                                  { name: 'total_cents', type: 'integer' }],
                                        primary_key: 'id' } } },
      models: { 'User' => { table_name: 'users', associations: [{ type: 'has_many', name: 'orders' }],
                            validations: [{ kind: 'presence', attributes: ['email'] }] },
                'Order' => { table_name: 'orders', associations: [{ type: 'belongs_to', name: 'user' }], validations: [] } },
      routes: { total_routes: 3, by_controller: { 'orders' => [{ verb: 'GET', path: '/orders', action: 'index' },
                                                               { verb: 'POST', path: '/orders', action: 'create' }],
                                                  'users' => [{ verb: 'GET', path: '/users/:id', action: 'show' }] } },
      controllers: { controllers: { 'OrdersController' => { actions: %w[index create] } } },
      conventions: { architecture: %w[hotwire service_objects], patterns: %w[sti], config_files: %w[config/database.yml] },
      gems: { notable_gems: [{ name: 'devise', category: 'auth' }, { name: 'sidekiq', category: 'jobs' }] },
      tests: { framework: 'rspec' }
    }
  end

  def render(serializer, ctx = context)
    serializer.new(ctx, config: config).send(:render_compact).gsub(RailsAiBridge::VERSION, 'VERSION')
  end

  def expect_golden(name, text)
    path = File.join(golden_dir, "#{name}.md")
    if ENV['UPDATE_GOLDEN']
      FileUtils.mkdir_p(golden_dir)
      File.write(path, text)
    end
    expect(text).to eq(File.read(path)), "#{name}.md differs from the golden file"
  end

  describe RailsAiBridge::Serializers::Providers::CodexSerializer do
    it 'matches the :per_assistant golden file' do
      allow(config).to receive(:context_layout).and_return(:per_assistant)
      expect_golden('codex_per_assistant', render(described_class))
    end

    it 'matches the :agents_md golden file' do
      allow(config).to receive(:context_layout).and_return(:agents_md)
      expect_golden('codex_agents_md', render(described_class))
    end

    it 'matches the golden file when no models are introspected' do
      allow(config).to receive(:context_layout).and_return(:per_assistant)
      expect_golden('codex_no_models', render(described_class, context.merge(models: {})))
    end

    it 'matches the golden file when the model list limit is zero' do
      allow(config).to receive_messages(context_layout: :per_assistant, codex_compact_model_list_limit: 0)
      expect_golden('codex_model_limit_zero', render(described_class))
    end

    it 'matches the golden file when the tool table is omitted' do
      allow(config).to receive(:context_layout).and_return(:agents_md)
      allow(RailsAiBridge::Serializers::ContextLayout).to receive(:omit_tool_table?).and_return(true)
      expect_golden('codex_omit_tool_table', render(described_class))
    end
  end

  describe RailsAiBridge::Serializers::Providers::CopilotSerializer do
    it 'matches the default golden file' do
      expect_golden('copilot', render(described_class))
    end

    it 'matches the golden file when no models are introspected' do
      expect_golden('copilot_no_models', render(described_class, context.merge(models: {})))
    end

    it 'matches the golden file when the model list limit is zero' do
      allow(config).to receive(:copilot_compact_model_list_limit).and_return(0)
      expect_golden('copilot_model_limit_zero', render(described_class))
    end

    it 'matches the golden file when the tool table is omitted' do
      allow(RailsAiBridge::Serializers::ContextLayout).to receive(:omit_tool_table?).and_return(true)
      expect_golden('copilot_omit_tool_table', render(described_class))
    end
  end
end
