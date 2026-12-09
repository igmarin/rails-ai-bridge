# frozen_string_literal: true

require 'spec_helper'

# Golden files for both context layouts, rendered from a fixed context so they do not move with the
# Rails matrix. The :per_assistant set was recorded from the 5.5 serializers (main at 0675c2d) and must
# stay byte-identical: 5.6 is non-breaking. Regenerate on purpose with `UPDATE_GOLDEN=1 bundle exec rspec <this file>`,
# then `git add -f spec/fixtures/golden` (.gitignore covers .claude/, .devin/ and .ai-context.json).
RSpec.describe 'context layout golden files' do
  let(:golden_root) { File.expand_path('../../../fixtures/golden', __dir__) }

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

  def render(dir)
    allow(RailsAiBridge.configuration).to receive(:output_dir_for).and_return(dir)
    RailsAiBridge::Serializers::ContextFileSerializer.new(context, fingerprint: 'a1b2c3d4e5f6').call
    tree(dir).transform_values { |text| normalize(text) }
  end

  # @return [Hash{String => String}] relative path => content, sorted by path
  def tree(dir)
    Dir.glob('**/*', File::FNM_DOTMATCH, base: dir).select { |rel| File.file?(File.join(dir, rel)) }.sort
       .index_with { |rel| File.read(File.join(dir, rel)) }
  end

  def normalize(text)
    text.gsub(/Generated at: \S+/, 'Generated at: TIME')
        .gsub(/"generated_at": "[^"]+"/, '"generated_at": "TIME"')
        .gsub(RailsAiBridge::VERSION, 'VERSION')
  end

  def expect_golden(name, files)
    dir = File.join(golden_root, name)
    if ENV['UPDATE_GOLDEN']
      FileUtils.rm_rf(dir)
      files.each { |rel, text| FileUtils.mkdir_p(File.dirname(File.join(dir, rel))) && File.write(File.join(dir, rel), text) }
    end
    expected = tree(dir)
    expect(files.keys).to eq(expected.keys)
    files.each { |rel, text| expect(text).to eq(expected[rel]), "#{name}/#{rel} differs from the golden file" }
  end

  it 'keeps the default :per_assistant output byte-identical' do
    Dir.mktmpdir { |dir| expect_golden('per_assistant', render(dir)) }
  end

  it 'renders the opt-in :agents_md layout' do
    allow(RailsAiBridge.configuration).to receive(:context_layout).and_return(:agents_md)
    Dir.mktmpdir { |dir| expect_golden('agents_md', render(dir)) }
  end
end
