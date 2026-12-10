# frozen_string_literal: true

require 'spec_helper'

# #378: +rails ai:query[section]+ runs the MCP tool classes, so the CLI and the
# MCP server share one code path and one JSON contract.
RSpec.describe RailsAiBridge::QueryCli do
  def run(section, env = {})
    described_class.new(section: section, env: env, root: Rails.root).call
  end

  around do |example|
    original = RailsAiBridge.configuration.preset
    RailsAiBridge.configuration.preset = :full
    RailsAiBridge::ContextProvider.reset!
    example.run
  ensure
    RailsAiBridge.configuration.preset = original
    RailsAiBridge::ContextProvider.reset!
  end

  describe 'section validation' do
    it 'fails with the valid section list on an unknown section' do
      result = run('nope')

      expect(result.status).to eq(1)
      expect(result.output).to include("Unknown section 'nope'")
      expect(result.output).to include('schema, models, routes')
    end

    it 'fails with the valid section list when no section is given' do
      result = run(nil)

      expect(result.status).to eq(1)
      expect(result.output).to include('Valid sections:')
    end

    it 'reports usage errors before any boot via #usage_error' do
      expect(described_class.new(section: 'nope', env: {}, root: Rails.root).usage_error).to include('Unknown section')
      expect(described_class.new(section: 'schema', env: {}, root: Rails.root).usage_error).to be_nil
    end

    it 'rejects a non-integer LIMIT before boot' do
      error = described_class.new(section: 'schema', env: { 'LIMIT' => 'abc' }, root: Rails.root).usage_error

      expect(error).to eq("LIMIT must be an integer (got 'abc')")
    end

    it 'rejects JSON combinations the payload cannot honor' do
      usage = ->(env) { described_class.new(section: env.delete(:section), env: env, root: Rails.root).usage_error }

      expect(usage.call(section: 'schema', 'FORMAT' => 'json', 'DETAIL' => 'summary')).to include('needs DETAIL=full')
      expect(usage.call(section: 'routes', 'FORMAT' => 'json', 'LIMIT' => '1')).to include('ignores LIMIT and OFFSET')
      expect(usage.call(section: 'schema', 'FORMAT' => 'json', 'TABLE' => 'users', 'DETAIL' => 'summary')).to be_nil
    end

    it 'rejects an unknown FORMAT' do
      expect(run('routes', 'FORMAT' => 'yaml').output).to include('FORMAT must be json or text')
    end

    it 'rejects FORMAT=json for a section without a JSON contract' do
      result = run('gems', 'FORMAT' => 'json')

      expect(result.status).to eq(1)
      expect(result.output).to include('FORMAT=json is supported for: schema, models, routes, config')
    end
  end

  describe 'text output' do
    it 'prints the same text the MCP tool returns' do
      expected = RailsAiBridge::Tools::GetRoutes.call(controller: 'users').content.first[:text]

      result = run('routes', 'CONTROLLER' => 'users')

      expect(result.status).to eq(0)
      expect(result.output).to eq(expected)
    end

    it 'maps filter env vars onto tool arguments (TABLE, DETAIL, LIMIT)' do
      expected = RailsAiBridge::Tools::GetSchema.call(detail: 'standard', limit: 1).content.first[:text]

      expect(run('schema', 'DETAIL' => 'standard', 'LIMIT' => '1').output).to eq(expected)
      expect(run('schema', 'TABLE' => 'users').output).to include('users')
    end

    it 'reads integer env vars as base 10 (LIMIT=08 is 8, not invalid octal)' do
      allow(RailsAiBridge::Tools::GetSchema).to receive(:call).and_call_original

      expect(run('schema', 'DETAIL' => 'standard', 'LIMIT' => '08').status).to eq(0)
      expect(RailsAiBridge::Tools::GetSchema).to have_received(:call).with(hash_including(limit: 8))
    end
  end

  describe 'views PATH collision' do
    it 'never passes the shell PATH as the view path' do
      allow(RailsAiBridge::Tools::GetView).to receive(:call).and_call_original

      run('views', 'PATH' => '/usr/bin:/bin')

      expect(RailsAiBridge::Tools::GetView).to have_received(:call).with(no_args)
    end

    it 'reads the view path from VIEW_PATH' do
      allow(RailsAiBridge::Tools::GetView).to receive(:call).and_call_original

      run('views', 'PATH' => '/usr/bin:/bin', 'VIEW_PATH' => 'users/index.html.erb')

      expect(RailsAiBridge::Tools::GetView).to have_received(:call).with(path: 'users/index.html.erb')
    end
  end

  describe 'FORMAT=json' do
    {
      'schema' => {},
      'models' => { 'MODEL' => 'User' },
      'routes' => {},
      'config' => {}
    }.each do |section, filters|
      it "prints JSON for #{section} that validates against the MCP tool's schema" do
        result = run(section, filters.merge('FORMAT' => 'json'))
        tool = described_class::SECTIONS.fetch(section).first

        expect(result.status).to eq(0)
        expect { RailsAiBridge::Tools::OutputSchemas.validate!(tool.tool_name, JSON.parse(result.output)) }.not_to raise_error
      end
    end

    it 'defaults the schema listing to detail: full so the answer is JSON' do
      expect(JSON.parse(run('schema', 'FORMAT' => 'json').output)).to have_key('tables')
    end

    it 'exits 1 with the tool message when the tool answers with an error instead of data' do
      result = run('models', 'MODEL' => 'Nope', 'FORMAT' => 'json')

      expect(result.status).to eq(1)
      expect(result.output).to include("Model 'Nope' not found")
    end

    it 'prints the full JSON above max_tool_response_chars and restores the cap' do
      config = RailsAiBridge.configuration
      original = config.max_tool_response_chars
      config.max_tool_response_chars = 50

      result = run('schema', 'FORMAT' => 'json')

      expect(result.status).to eq(0)
      expect(result.output.length).to be > 50
      expect(JSON.parse(result.output)).to have_key('tables')
      expect(config.max_tool_response_chars).to eq(50)
    ensure
      config.max_tool_response_chars = original
    end
  end

  describe 'STATIC=1' do
    it 'answers static-capable sections from a StaticApp without the booted app' do
      expect(RailsAiBridge::AppScope).to receive(:with_app).with(kind_of(RailsAiBridge::StaticApp)).and_call_original

      result = run('schema', 'STATIC' => '1', 'FORMAT' => 'json')

      expect(result.status).to eq(0)
      expect(JSON.parse(result.output)['tables']).to include('users')
      expect { RailsAiBridge::Tools::OutputSchemas.validate!('rails_get_schema', JSON.parse(result.output)) }.not_to raise_error
    end

    it 'fails clearly for sections that need a booted app' do
      result = run('routes', 'STATIC' => '1')

      expect(result.status).to eq(1)
      expect(result.output).to include('routes needs a booted app')
      expect(result.output).to include('schema, gems, conventions, tests')
    end
  end
end
