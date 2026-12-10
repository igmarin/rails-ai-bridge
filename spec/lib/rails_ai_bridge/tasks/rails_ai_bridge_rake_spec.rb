# frozen_string_literal: true

require 'spec_helper'
require 'rake'
require_relative '../../../support/rake_spec_helpers'

RSpec.describe 'rails_ai_bridge rake tasks' do
  let(:rake) { Rake.application }
  let(:task_path) { File.expand_path('../../../../lib/rails_ai_bridge/tasks/rails_ai_bridge.rake', __dir__) }
  let(:result) { { written: [], skipped: [] } }
  let!(:original_context_mode) { RailsAiBridge.configuration.context_mode }
  let!(:original_managed_region) { RailsAiBridge.configuration.managed_region }
  let!(:original_rake_application) { Rake.application }

  before do
    # Ensure ENV keys that affect rake tasks start in a known state
    ENV.delete('FORMAT')
    ENV.delete('CONFIRM')
    ENV.delete('CONTEXT_MODE')
    ENV.delete('CHECK')
    ENV.delete('MERGE')

    # Setup new Rake application for each test to avoid state leakage
    Rake.application = Rake::Application.new
    Rake::Task.define_task(:environment)
    load task_path

    rake.tasks.each(&:reenable)
    allow(RailsAiBridge).to receive(:generate_context).and_return(result)
  end

  after do
    # Restore original Rake application and clean up ENV mutations
    Rake.application = original_rake_application
    RailsAiBridge.configuration.context_mode = original_context_mode
    RailsAiBridge.configuration.managed_region = original_managed_region
    ENV.delete('FORMAT')
    ENV.delete('CONFIRM')
    ENV.delete('CONTEXT_MODE')
    ENV.delete('CHECK')
    ENV.delete('MERGE')
  end

  describe 'MERGE env var' do
    it 'turns managed regions on for ai:bridge' do
      ENV['MERGE'] = '1'
      expect { rake['ai:bridge'].invoke }.to output(/Managed region: on/).to_stdout
      expect(RailsAiBridge.configuration.managed_region).to be true
    end

    it 'turns managed regions off when explicitly disabled' do
      RailsAiBridge.configuration.managed_region = true
      ENV['MERGE'] = '0'
      expect { rake['ai:bridge'].invoke }.to output(/Managed region: off/).to_stdout
      expect(RailsAiBridge.configuration.managed_region).to be false
    end

    it 'leaves the configured value alone when unset' do
      RailsAiBridge.configuration.managed_region = true
      rake['ai:bridge'].invoke
      expect(RailsAiBridge.configuration.managed_region).to be true
    end

    it 'applies to per-format tasks' do
      ENV['MERGE'] = 'true'
      rake['ai:bridge:claude'].invoke
      expect(RailsAiBridge.configuration.managed_region).to be true
    end

    it 'stays off when MERGE=0 and config is already false' do
      ENV['MERGE'] = '0'
      expect { rake['ai:bridge'].invoke }.to output(/Managed region: off/).to_stdout
      expect(RailsAiBridge.configuration.managed_region).to be false
    end
  end

  describe 'ai:bridge' do
    it 'calls generate_context with the :all format' do
      rake['ai:bridge'].invoke
      expect(RailsAiBridge).to have_received(:generate_context).with(format: :all, split_rules: true, on_conflict: :overwrite)
    end

    it 'prints written and skipped files' do
      result[:written] = ['/foo/CLAUDE.md']
      result[:skipped] = ['/foo/.cursorrules']

      expect { rake['ai:bridge'].invoke }.to output(%r{✅ /foo/CLAUDE\.md.*⏭️  /foo/\.cursorrules \(unchanged\)}m).to_stdout
    end
  end

  describe 'ai:bridge_for' do
    it 'calls generate_context with the specified format' do
      rake['ai:bridge_for'].invoke('cursor')
      expect(RailsAiBridge).to have_received(:generate_context).with(format: :cursor, split_rules: true, on_conflict: :overwrite)
    end

    it 'calls generate_context with format from ENV' do
      ENV['FORMAT'] = 'codex'
      rake['ai:bridge_for'].invoke
      expect(RailsAiBridge).to have_received(:generate_context).with(format: :codex, split_rules: true, on_conflict: :overwrite)
    ensure
      ENV.delete('FORMAT')
    end

    it 'defaults to claude when no format is specified' do
      ENV.delete('FORMAT') # Ensure no ENV variable is interfering
      rake['ai:bridge_for'].invoke
      expect(RailsAiBridge).to have_received(:generate_context).with(format: :claude, split_rules: true, on_conflict: :overwrite)
    end

    it 'passes unknown formats as symbols' do
      ENV['FORMAT'] = 'unknown_format_xyz'
      rake['ai:bridge_for'].invoke
      expect(RailsAiBridge).to have_received(:generate_context).with(format: :unknown_format_xyz, split_rules: true, on_conflict: :overwrite)
    ensure
      ENV.delete('FORMAT')
    end
  end

  describe 'ai:bridge:full' do
    it 'sets context_mode to :full and calls generate_context with :all' do
      rake['ai:bridge:full'].invoke
      expect(RailsAiBridge.configuration.context_mode).to eq(:full)
      expect(RailsAiBridge).to have_received(:generate_context).with(format: :all, split_rules: true, on_conflict: :overwrite)
    end
  end

  describe 'ai:serve' do
    it 'starts the MCP server with stdio transport' do
      allow(RailsAiBridge).to receive(:start_mcp_server).with(transport: :stdio)
      rake['ai:serve'].invoke
    end
  end

  describe 'ai:serve_http' do
    it 'starts the MCP server with http transport' do
      allow(RailsAiBridge).to receive(:start_mcp_server).with(transport: :http)
      rake['ai:serve_http'].invoke
    end
  end

  describe 'ai:inspect' do
    it 'prints introspection summary to stdout' do
      allow(RailsAiBridge).to receive(:introspect).and_return({
                                                                app_name: 'TestApp',
                                                                rails_version: '7.1.3',
                                                                ruby_version: '3.3.0',
                                                                schema: { adapter: 'postgresql', total_tables: 5 },
                                                                models: { 'User' => {}, 'Post' => {} },
                                                                routes: { total_routes: 10 },
                                                                jobs: { jobs: [], mailers: [] },
                                                                conventions: { architecture: ['Service Objects'] }
                                                              })

      expect { rake['ai:inspect'].invoke }.to output(
        /TestApp — AI Context Summary.*Rails 7\.1\.3 \| Ruby 3\.3\.0.*📦 Database: 5 tables \(postgresql\).*🏗️  Models: 2.*🛤️  Routes: 10.*🏛️  Architecture: Service Objects/m
      ).to_stdout
    end

    it 'handles introspection errors gracefully' do
      allow(RailsAiBridge).to receive(:introspect).and_return({
                                                                app_name: 'TestApp',
                                                                rails_version: '7.1.3',
                                                                ruby_version: '3.3.0',
                                                                schema: { error: 'DB connection failed' }
                                                              })

      expect { rake['ai:inspect'].invoke }.to output(/TestApp — AI Context Summary/).to_stdout
      rake['ai:inspect'].reenable
      expect { rake['ai:inspect'].invoke }.not_to output(/📦 Database/).to_stdout
    end

    it 'prints top-level introspection warnings (#373)' do
      allow(RailsAiBridge).to receive(:introspect).and_return({
                                                                app_name: 'TestApp',
                                                                warnings: ['models: eager load failed: LoadError: x']
                                                              })

      expect { rake['ai:inspect'].invoke }.to output(
        /⚠️  Warnings \(results may be partial\):\n  - models: eager load failed: LoadError: x/
      ).to_stdout
    end

    it 'prints no warnings section when there are none' do
      allow(RailsAiBridge).to receive(:introspect).and_return({ app_name: 'TestApp' })

      expect { rake['ai:inspect'].invoke }.not_to output(/Warnings/).to_stdout
    end
  end

  describe 'ai:bridge:check (#376)' do
    def stub_check(stale: [], missing: [])
      checker = instance_double(RailsAiBridge::Doctor::StaleContextFiles,
                                call: RailsAiBridge::Doctor::StaleContextFiles::Result.new(stale: stale, missing: missing))
      allow(RailsAiBridge::Doctor::StaleContextFiles).to receive(:new).and_return(checker)
    end

    it 'exits 0 and says so when every file is fresh' do
      stub_check

      expect { rake['ai:bridge:check'].invoke }.to output(/AI bridge files are up to date/).to_stdout
    end

    it 'prints stale and missing paths and exits 1' do
      stub_check(stale: ['CLAUDE.md'], missing: ['AGENTS.md'])

      expect do
        expect { rake['ai:bridge:check'].invoke }.to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
      end.to output(/CLAUDE\.md \(stale\).*AGENTS\.md \(missing\)/m).to_stdout
    end

    context 'with real generation into a fixture output dir' do
      around do |example|
        original = RailsAiBridge.configuration.output_dir
        RailsAiBridge.configuration.output_dir = Dir.mktmpdir('bridge-check-rake-')
        example.run
      ensure
        FileUtils.rm_rf(RailsAiBridge.configuration.output_dir)
        RailsAiBridge.configuration.output_dir = original
        RailsAiBridge::ContextProvider.reset!
      end

      before { allow(RailsAiBridge).to receive(:generate_context).and_call_original }

      # Same guards as write_fresh_fixture in stale_context_files_spec: GC first (a stub_const
      # class freed mid-run changes the listed classes), an explicit app, and a reset context.
      def generate_fixture(**options)
        GC.start
        RailsAiBridge::ContextProvider.reset!
        RailsAiBridge.generate_context(Rails.application, **options)
        RailsAiBridge::ContextProvider.reset!
      end

      # An unexpected `exit 1` would otherwise end the whole RSpec worker silently; fail the
      # example instead, with the task's output.
      def invoke_expecting_success(name)
        original = $stdout
        output = StringIO.new
        $stdout = output
        rake[name].invoke
        output.string
      rescue SystemExit => error
        raise RSpec::Expectations::ExpectationNotMetError, "#{name} exited #{error.status}:\n#{output.string}"
      ensure
        $stdout = original
      end

      it 'exits 1 when an installed format lost a file' do
        generate_fixture(format: :claude, split_rules: true)
        File.delete(File.join(RailsAiBridge.configuration.output_dir, 'CLAUDE.md'))

        expect do
          expect { rake['ai:bridge:check'].invoke }.to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
        end.to output(/CLAUDE\.md \(missing\).*ai:bridge:refresh/m).to_stdout
      end

      it 'exits 0 on an empty output dir (no format installed)' do
        expect(invoke_expecting_success('ai:bridge:check')).to include('up to date')
      end

      it 'ai:bridge:refresh rewrites installed formats only, with their own split_rules setting' do
        dir = RailsAiBridge.configuration.output_dir
        generate_fixture(format: :gemini, split_rules: false)
        generate_fixture(format: :claude, split_rules: true)
        File.delete(File.join(dir, 'CLAUDE.md'))

        invoke_expecting_success('ai:bridge:refresh')
        expect(File).to exist(File.join(dir, 'CLAUDE.md'))
        expect(RailsAiBridge::Doctor::StaleContextFiles.files_under(dir))
          .to all(match(%r{\A(CLAUDE\.md|GEMINI\.md|\.claude/rules/)}))
      ensure
        rake['ai:bridge:refresh'].reenable
      end

      it 'ai:bridge:refresh keeps split rules off for a format installed without them' do
        dir = RailsAiBridge.configuration.output_dir
        path = File.join(dir, 'CLAUDE.md')
        generate_fixture(format: :claude, split_rules: false)
        File.write(path, "# stale\n")

        invoke_expecting_success('ai:bridge:refresh')
        expect(File.read(path)).not_to eq("# stale\n")
        expect(Dir).not_to exist(File.join(dir, '.claude/rules'))
      ensure
        rake['ai:bridge:refresh'].reenable
      end

      it 'ai:bridge:refresh rewrites a stale shared AGENTS.md when :codex is the only format (:agents_md)' do
        config = RailsAiBridge.configuration
        original_layout = config.context_layout
        config.context_layout = :agents_md
        path = File.join(config.output_dir, 'AGENTS.md')
        generate_fixture(format: :codex, split_rules: false)
        File.write(path, "# stale\n")

        invoke_expecting_success('ai:bridge:refresh')
        expect(File.read(path)).not_to eq("# stale\n")
        expect(RailsAiBridge::Doctor::StaleContextFiles.files_under(config.output_dir)).to eq(['AGENTS.md'])
      ensure
        config.context_layout = original_layout
        rake['ai:bridge:refresh'].reenable
      end

      it 'exits 0 on a freshly generated fixture' do
        generate_fixture(format: :all, split_rules: true)

        expect(invoke_expecting_success('ai:bridge:check')).to include('up to date')
      end
    end

    it 'never writes files' do
      stub_check

      expect { rake['ai:bridge:check'].invoke }.to output.to_stdout
      expect(RailsAiBridge).not_to have_received(:generate_context)
    end
  end

  describe 'ai:doctor' do
    it 'runs diagnostic checks' do
      doctor_result = { score: 100, checks: [double(name: 'Check1', message: 'OK', status: :pass, fix: nil)] }
      doctor_instance = double('Doctor', run: doctor_result)
      allow(RailsAiBridge::Doctor).to receive(:new).and_return(doctor_instance)

      expect { rake['ai:doctor'].invoke }.to output(
        %r{🩺 Running AI readiness diagnostics\.\.\..*✅ Check1: OK.*AI Readiness Score: 100/100}m
      ).to_stdout
    end
  end

  # New test for gemini
  describe 'ai:bridge:gemini' do
    it 'calls generate_context with the :gemini format' do
      rake['ai:bridge:gemini'].invoke
      expect(RailsAiBridge).to have_received(:generate_context).with(format: :gemini, split_rules: true, on_conflict: :overwrite)
    end
  end

  describe 'ai:check' do
    context 'when checks pass or warn' do
      it 'outputs results and exits normally' do
        doctor_result = {
          score: 80,
          checks: [
            double(name: 'CheckPass', message: 'Passed check', status: :pass, fix: nil),
            double(name: 'CheckWarn', message: 'Warning check', status: :warn, fix: 'Fix this warn')
          ]
        }
        doctor_instance = double('Doctor', run: doctor_result)
        allow(RailsAiBridge::Doctor).to receive(:new).and_return(doctor_instance)

        expect { rake['ai:check'].invoke }.to output(
          %r{🩺 Running AI readiness diagnostics\.\.\..*✅ CheckPass: Passed check.*⚠️  CheckWarn: Warning check.*AI Readiness Score: 80/100.*✅ Diagnostics passed\.}m
        ).to_stdout
      end
    end

    context 'when a check fails' do
      it 'exits with exit code 1' do
        doctor_result = {
          score: 40,
          checks: [
            double(name: 'CheckFail', message: 'Failed check', status: :fail, fix: 'Fix this fail')
          ]
        }
        doctor_instance = double('Doctor', run: doctor_result)
        allow(RailsAiBridge::Doctor).to receive(:new).and_return(doctor_instance)

        expect { rake['ai:check'].invoke }.to raise_error(SystemExit) do |error|
          expect(error.status).to eq(1)
        end
      end
    end
  end

  describe 'CHECK=1 integration' do
    before do
      ENV['CHECK'] = '1'
    end

    after do
      ENV.delete('CHECK')
    end

    context 'when checks pass' do
      it 'proceeds to run context generation' do
        doctor_result = {
          score: 100,
          checks: [double(name: 'CheckPass', message: 'Passed check', status: :pass, fix: nil)]
        }
        doctor_instance = double('Doctor', run: doctor_result)
        allow(RailsAiBridge::Doctor).to receive(:new).and_return(doctor_instance)

        expect { rake['ai:bridge'].invoke }.to output(/Proceeding with file generation/).to_stdout
        expect(RailsAiBridge).to have_received(:generate_context)
      end
    end

    context 'when a check fails' do
      it 'aborts and does not run context generation' do
        doctor_result = {
          score: 50,
          checks: [double(name: 'CheckFail', message: 'Failed check', status: :fail, fix: 'Fix this')]
        }
        doctor_instance = double('Doctor', run: doctor_result)
        allow(RailsAiBridge::Doctor).to receive(:new).and_return(doctor_instance)

        expect { rake['ai:bridge'].invoke }.to raise_error(SystemExit)
        expect(RailsAiBridge).not_to have_received(:generate_context)
      end
    end
  end

  describe 'ai:registry:validate' do
    # The top-level group already defines six memoized helpers — the
    # RSpec/MultipleMemoizedHelpers limit — so this block manages the manifest
    # path with an `around` hook and a helper method instead of `let`s or
    # instance variables (which RSpec/InstanceVariable forbids).
    around do |example|
      registry = RailsAiBridge.configuration.registry
      original_path = registry.registry_manifest_path
      tmp_dir = Dir.mktmpdir
      registry.registry_manifest_path = File.join(tmp_dir, 'registry.json')

      example.run
    ensure
      registry.registry_manifest_path = original_path
      FileUtils.rm_rf(tmp_dir)
    end

    def manifest_path
      RailsAiBridge.configuration.registry.registry_manifest_path
    end

    context 'when the manifest is valid' do
      before do
        File.write(manifest_path, JSON.generate({
                                                  'version' => '1.0.0',
                                                  'packs' => { 'core' => { 'source' => 'igmarin/ruby-core-skills' } },
                                                  'default_stack' => %w[core]
                                                }))
      end

      it 'reports success with version and pack count' do
        expect { rake['ai:registry:validate'].invoke }
          .to output(/is valid \(version: 1\.0\.0, packs: 1\)/).to_stdout
      end
    end

    context 'when the manifest is structurally invalid' do
      before do
        File.write(manifest_path, JSON.generate({
                                                  'version' => '1.0.0',
                                                  'packs' => { 'core' => { 'source' => '' } }
                                                }))
      end

      it 'prints the validation error to stderr and exits 1' do
        expect { rake['ai:registry:validate'].invoke }
          .to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
          .and output(/validation failed.*source.*non-empty/m).to_stderr
      end
    end

    context 'when the manifest file does not exist' do
      it 'reports the missing file and exits 1' do
        expect { rake['ai:registry:validate'].invoke }
          .to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
          .and output(/not found/).to_stderr
      end
    end

    context 'when the manifest contains invalid JSON' do
      before do
        File.write(manifest_path, '{ not valid json }')
      end

      it 'reports the parse error and exits 1' do
        expect { rake['ai:registry:validate'].invoke }
          .to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
          .and output(/invalid JSON/).to_stderr
      end
    end
  end

  describe 'ai:skills:list output formats' do
    # No memoized helpers here: the top-level group already defines six,
    # which is the RSpec/MultipleMemoizedHelpers limit.
    before do
      resolver = instance_double(RailsAiBridge::Registry::Resolver)
      allow(RailsAiBridge::Registry).to receive(:build_resolver).and_return(resolver)
      allow(resolver).to receive_messages(
        list_skills: [
          RailsAiBridge::Registry::SkillSummary.new(name: 'code-review', pack: 'rails', description: 'Review code.')
        ],
        active_packs: []
      )
    end

    it 'prints the human-readable table by default' do
      expect { rake['ai:skills:list'].invoke }.to output(/Available Skills \(1\)/).to_stdout
    end

    it 'prints a parseable JSON document for the json format argument' do
      json = capture_stdout { rake['ai:skills:list'].invoke('json') }
      parsed = JSON.parse(json)

      expect(parsed.keys).to contain_exactly('packs', 'skills')
      expect(parsed['skills'].first['name']).to eq('code-review')
    end

    it 'prints JSON when FORMAT=json is set' do
      ENV['FORMAT'] = 'json'
      json = capture_stdout { rake['ai:skills:list'].invoke }

      expect { JSON.parse(json) }.not_to raise_error
    end

    def capture_stdout
      original = $stdout
      $stdout = StringIO.new
      yield
      $stdout.string
    ensure
      $stdout = original
    end
  end

  describe 'CONTEXT_MODE env var' do
    it 'overrides the configured context mode' do
      # The group-level +after+ hook restores the previous context_mode.
      with_env('CONTEXT_MODE' => 'compact') do
        expect { rake['ai:bridge'].invoke }.to output(/📐 Context mode: compact/).to_stdout
        expect(RailsAiBridge.configuration.context_mode).to eq(:compact)
      end
    end
  end

  describe 'CONFIRM env var' do
    it 'passes on_conflict: :prompt when CONFIRM is truthy' do
      with_env('CONFIRM' => '1') do
        rake['ai:bridge'].invoke

        expect(RailsAiBridge).to have_received(:generate_context).with(format: :all, split_rules: true, on_conflict: :prompt)
      end
    end
  end

  describe 'ai:inspect edge cases' do
    def introspect_hash(overrides = {})
      {
        app_name: 'TestApp',
        rails_version: '7.1.3',
        ruby_version: '3.3.0',
        schema: { adapter: 'postgresql', total_tables: 5 },
        models: { 'User' => {} },
        routes: { total_routes: 10 },
        jobs: { jobs: [], mailers: [] },
        conventions: { architecture: ['Service Objects'] }
      }.merge(overrides)
    end

    it 'omits the database line when schema is absent' do
      allow(RailsAiBridge).to receive(:introspect).and_return(introspect_hash(schema: nil))

      expect { rake['ai:inspect'].invoke }.not_to output(/📦 Database/).to_stdout
    end

    it 'omits the database line when schema has an error' do
      allow(RailsAiBridge).to receive(:introspect).and_return(introspect_hash(schema: { error: 'boom' }))

      expect { rake['ai:inspect'].invoke }.not_to output(/📦 Database/).to_stdout
    end

    it 'prints the model count when models is a non-Hash collection' do
      allow(RailsAiBridge).to receive(:introspect).and_return(introspect_hash(models: %w[User Post]))

      expect { rake['ai:inspect'].invoke }.to output(/🏗️  Models: 2/).to_stdout
    end

    it 'omits the models line when models has an error' do
      allow(RailsAiBridge).to receive(:introspect).and_return(introspect_hash(models: { error: 'boom' }))

      expect { rake['ai:inspect'].invoke }.not_to output(/🏗️  Models/).to_stdout
    end

    it 'omits the models line when models is absent' do
      allow(RailsAiBridge).to receive(:introspect).and_return(introspect_hash(models: nil))

      expect { rake['ai:inspect'].invoke }.not_to output(/🏗️  Models/).to_stdout
    end

    it 'omits the routes line when routes is absent' do
      allow(RailsAiBridge).to receive(:introspect).and_return(introspect_hash(routes: nil))

      expect { rake['ai:inspect'].invoke }.not_to output(/🛤️  Routes/).to_stdout
    end

    it 'omits the routes line when routes has an error' do
      allow(RailsAiBridge).to receive(:introspect).and_return(introspect_hash(routes: { error: 'boom' }))

      expect { rake['ai:inspect'].invoke }.not_to output(/🛤️  Routes/).to_stdout
    end

    it 'omits the jobs lines when jobs is absent' do
      allow(RailsAiBridge).to receive(:introspect).and_return(introspect_hash(jobs: nil))

      expect { rake['ai:inspect'].invoke }.not_to output(/⚡ Jobs/).to_stdout
    end

    it 'prints zero jobs when the jobs list is missing' do
      allow(RailsAiBridge).to receive(:introspect).and_return(introspect_hash(jobs: { mailers: [] }))

      expect { rake['ai:inspect'].invoke }.to output(/⚡ Jobs: 0/).to_stdout
    end

    it 'omits the architecture line when conventions are absent' do
      allow(RailsAiBridge).to receive(:introspect).and_return(introspect_hash(conventions: nil))

      expect { rake['ai:inspect'].invoke }.not_to output(/🏛️  Architecture/).to_stdout
    end

    it 'omits the architecture line when the architecture list is empty' do
      allow(RailsAiBridge).to receive(:introspect).and_return(introspect_hash(conventions: { architecture: [] }))

      expect { rake['ai:inspect'].invoke }.not_to output(/🏛️  Architecture/).to_stdout
    end

    it 'omits the architecture line when architecture is absent' do
      allow(RailsAiBridge).to receive(:introspect).and_return(introspect_hash(conventions: {}))

      expect { rake['ai:inspect'].invoke }.not_to output(/🏛️  Architecture/).to_stdout
    end
  end

  describe 'NETWORK env var' do
    it 'probes providers for ai:doctor when NETWORK=1' do
      doctor_result = { score: 100, checks: [] }
      doctor_instance = double('Doctor', run: doctor_result)
      expect(RailsAiBridge::Doctor).to receive(:new).with(network: true).and_return(doctor_instance)

      with_env('NETWORK' => '1') { rake['ai:doctor'].invoke }
    end

    it 'probes providers for ai:check when NETWORK=1' do
      doctor_result = { score: 100, checks: [] }
      doctor_instance = double('Doctor', run: doctor_result)
      expect(RailsAiBridge::Doctor).to receive(:new).with(network: true).and_return(doctor_instance)

      with_env('NETWORK' => '1') { rake['ai:check'].invoke }
    end
  end

  describe 'ai:registry:validate without version' do
    around do |example|
      registry = RailsAiBridge.configuration.registry
      original_path = registry.registry_manifest_path
      tmp_dir = Dir.mktmpdir
      registry.registry_manifest_path = File.join(tmp_dir, 'registry.json')

      example.run
    ensure
      registry.registry_manifest_path = original_path
      FileUtils.rm_rf(tmp_dir)
    end

    it 'reports the version as unspecified when the manifest has none' do
      File.write(
        RailsAiBridge.configuration.registry.registry_manifest_path,
        JSON.generate('packs' => { 'core' => { 'source' => 'igmarin/ruby-core-skills' } })
      )

      expect { rake['ai:registry:validate'].invoke }.to output(/version: unspecified/).to_stdout
    end
  end

  describe 'ai:skills:resolve' do
    def stub_presenter(output)
      resolver = instance_double(RailsAiBridge::Registry::Resolver)
      presenter = instance_double(RailsAiBridge::Registry::RakePresenter, resolve_skill_output: output)
      allow(RailsAiBridge::Registry::RakePresenter).to receive_messages(require_resolver!: resolver, new: presenter)
    end

    it 'prints the resolved skill output and exits normally' do
      stub_presenter('# code-review (from pack: rails)')

      expect { rake['ai:skills:resolve'].invoke('rails', 'code-review') }.to output(/# code-review/).to_stdout
    end

    it 'resolves a skill name from the SKILL env var' do
      stub_presenter('# code-review (from pack: rails)')

      with_env('SKILL' => 'code-review') do
        expect { rake['ai:skills:resolve'].invoke }.to output(/# code-review/).to_stdout
      end
    end

    it 'exits 1 with usage instructions when no skill name is given' do
      stub_presenter('unused')

      expect { rake['ai:skills:resolve'].invoke }
        .to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
        .and output(/Usage: rails "ai:skills:resolve\[pack_name,skill_name\]"/).to_stderr
    end

    it 'exits 1 when the skill is not found' do
      stub_presenter("Skill 'missing' not found in any loaded pack.\n")

      expect { rake['ai:skills:resolve'].invoke('rails', 'missing') }
        .to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
    end
  end

  describe 'ai:skills:clear_cache' do
    around do |example|
      registry = RailsAiBridge.configuration.registry
      original_cache_dir = registry.skill_cache_dir
      tmp_dir = Dir.mktmpdir
      registry.skill_cache_dir = tmp_dir

      example.run
    ensure
      registry.skill_cache_dir = original_cache_dir
      FileUtils.rm_rf(tmp_dir)
    end

    it 'aborts when the cache dir is blank' do
      RailsAiBridge.configuration.registry.skill_cache_dir = ''

      expect { rake['ai:skills:clear_cache'].invoke }.to raise_error(SystemExit, /skill_cache_dir is empty/)
    end

    it 'exits 0 when the cache dir does not exist' do
      RailsAiBridge.configuration.registry.skill_cache_dir = File.join(Dir.tmpdir, 'rails-ai-bridge-no-such-cache-dir')

      expect { rake['ai:skills:clear_cache'].invoke }
        .to raise_error(SystemExit) { |error| expect(error.status).to eq(0) }
        .and output(/Cache directory does not exist/).to_stdout
    end

    it 'removes cached pack directories and invalidates the resolver cache' do
      cache_dir = RailsAiBridge.configuration.registry.skill_cache_dir.to_s
      FileUtils.mkdir_p(File.join(cache_dir, 'core'))
      FileUtils.mkdir_p(File.join(cache_dir, 'rails'))
      File.write(File.join(cache_dir, 'notes.txt'), 'not a pack')

      allow(RailsAiBridge::Registry).to receive(:invalidate_resolver_cache!)

      expect { rake['ai:skills:clear_cache'].invoke }.to output(/Cleared 2 cached pack\(s\)/).to_stdout

      expect(Dir.exist?(File.join(cache_dir, 'core'))).to be(false)
      expect(Dir.exist?(File.join(cache_dir, 'rails'))).to be(false)
      expect(File.exist?(File.join(cache_dir, 'notes.txt'))).to be(true)
    end

    it 'aborts when the cache dir is a protected root' do
      # The task refuses to clear caches rooted at "/", the process working
      # directory, or the home directory; the repo root (Dir.pwd) is one of them.
      RailsAiBridge.configuration.registry.skill_cache_dir = Dir.pwd

      expect { rake['ai:skills:clear_cache'].invoke }.to raise_error(SystemExit, /unsafe path/)
    end
  end
end
