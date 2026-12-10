# frozen_string_literal: true

require 'spec_helper'
require 'open3'
require 'tmpdir'

# #378: extras/claude-code-plugin (not packaged in the gem). The SessionStart hook
# is exercised at shell level against a fake bin/rails in a tmpdir.
RSpec.describe 'extras/claude-code-plugin' do
  let(:plugin_root) { File.expand_path('../../extras/claude-code-plugin', __dir__) }
  let(:script) { File.join(plugin_root, 'scripts', 'session-start.sh') }

  describe 'manifest and hooks' do
    let(:manifest) { JSON.parse(File.read(File.join(plugin_root, '.claude-plugin', 'plugin.json'))) }
    let(:hooks) { JSON.parse(File.read(File.join(plugin_root, 'hooks', 'hooks.json'))) }

    it 'has a kebab-case name plus version, description and author' do
      expect(manifest['name']).to match(/\A[a-z0-9]+(-[a-z0-9]+)*\z/)
      expect(manifest).to include('version', 'description')
      expect(manifest.dig('author', 'name')).to be_a(String)
    end

    it 'wraps a SessionStart command hook (with a timeout) in a top-level "hooks" key' do
      handler = hooks.dig('hooks', 'SessionStart', 0, 'hooks', 0)

      expect(handler).to include('type' => 'command', 'timeout' => a_value_between(1, 600))
      expect(handler['command']).to include('${CLAUDE_PLUGIN_ROOT}', 'scripts/session-start.sh')
    end

    it 'ships an executable hook script' do
      expect(File.executable?(script)).to be true
    end

    it 'is not packaged in the gem' do
      spec = Gem::Specification.load(File.expand_path('../../rails-ai-bridge.gemspec', __dir__))

      expect(spec.files.grep(/extras/)).to be_empty
    end
  end

  describe 'session-start.sh' do
    let(:app) { Dir.mktmpdir('claude-plugin-hook-') }
    let(:log) { File.join(app, 'rails.log') }

    after { FileUtils.rm_rf(app) }

    # Fake bin/rails: logs its args; ai:bridge:check prints CHECK_OUTPUT and exits
    # CHECK_STATUS; ai:bridge:refresh exits BRIDGE_STATUS.
    def write_fake_rails
      FileUtils.mkdir_p(File.join(app, 'bin'))
      path = File.join(app, 'bin', 'rails')
      File.write(path, <<~SH)
        #!/bin/sh
        echo "$*" >> "#{log}"
        case "$1" in
          ai:bridge:check) printf '%b' "$CHECK_OUTPUT"; exit "${CHECK_STATUS:-0}" ;;
          ai:bridge:refresh) echo "CONFIRM=$CONFIRM stdin=$(cat)" > "#{log}.bridge"; exit "${BRIDGE_STATUS:-0}" ;;
        esac
      SH
      File.chmod(0o755, path)
    end

    def write_lockfile(content = "    rails-ai-bridge (5.6.0)\n")
      File.write(File.join(app, 'Gemfile.lock'), content)
    end

    def run_hook(env = {})
      Open3.capture3({ 'CLAUDE_PROJECT_DIR' => app }.merge(env), script, stdin_data: '{"hook_event_name":"SessionStart"}')
    end

    def rails_calls
      File.exist?(log) ? File.readlines(log, chomp: true) : []
    end

    context 'with a Rails app that uses the gem' do
      before do
        write_fake_rails
        write_lockfile
      end

      it 'stays silent and does not regenerate when the files are fresh' do
        stdout, _stderr, status = run_hook('CHECK_STATUS' => '0', 'CHECK_OUTPUT' => 'up to date\n')

        expect(status.exitstatus).to eq(0)
        expect(stdout).to eq('')
        expect(rails_calls).to eq(['ai:bridge:check'])
      end

      it 'regenerates stale files and prints one summary line' do
        stdout, _stderr, status = run_hook('CHECK_STATUS' => '1', 'CHECK_OUTPUT' => '  x CLAUDE.md (stale)\n  x AGENTS.md (missing)\n')

        expect(status.exitstatus).to eq(0)
        # Not `ai:bridge`, which writes every format, installed or not (#418).
        expect(rails_calls).to eq(%w[ai:bridge:check ai:bridge:refresh])
        expect(stdout.lines.size).to eq(1)
        expect(stdout).to include('regenerated 2 stale or missing file(s)')
      end

      it 'regenerates without prompting even when CONFIRM=1 is exported, and never hands over the hook stdin' do
        run_hook('CHECK_STATUS' => '1', 'CHECK_OUTPUT' => 'CLAUDE.md (stale)\n', 'CONFIRM' => '1')

        expect(File.read("#{log}.bridge").strip).to eq('CONFIRM=0 stdin=')
      end

      it 'does not regenerate a stale file that has uncommitted changes' do
        git = ->(*args) { system('git', '-C', app, *args, out: File::NULL, err: File::NULL) }
        git.call('init', '-q')
        File.write(File.join(app, 'CLAUDE.md'), "generated\n")
        git.call('add', 'CLAUDE.md')
        git.call('-c', 'user.name=t', '-c', 'user.email=t@example.test', 'commit', '-q', '-m', 'init')
        File.write(File.join(app, 'CLAUDE.md'), "generated\nmy notes\n")

        stdout, _stderr, status = run_hook('CHECK_STATUS' => '1', 'CHECK_OUTPUT' => '  x CLAUDE.md (stale)\n')

        expect(status.exitstatus).to eq(0)
        expect(rails_calls).to eq(['ai:bridge:check'])
        expect(stdout).to include('uncommitted changes')
      end

      it 'reports a failed regeneration in one line and still exits 0' do
        stdout, _stderr, status = run_hook('CHECK_STATUS' => '1', 'CHECK_OUTPUT' => 'CLAUDE.md (stale)\n', 'BRIDGE_STATUS' => '1')

        expect(status.exitstatus).to eq(0)
        expect(stdout.lines.size).to eq(1)
        expect(stdout).to include('regeneration failed')
      end

      it 'stays silent when the check fails for another reason (boot error, older gem without the task)' do
        stdout, _stderr, status = run_hook('CHECK_STATUS' => '1', 'CHECK_OUTPUT' => "Don't know how to build task\n")

        expect(status.exitstatus).to eq(0)
        expect(stdout).to eq('')
        expect(rails_calls).to eq(['ai:bridge:check'])
      end
    end

    it 'is a no-op outside a Rails app' do
      write_lockfile

      stdout, stderr, status = run_hook

      expect([stdout, stderr, status.exitstatus]).to eq(['', '', 0])
    end

    it 'is a no-op when the app does not use the gem' do
      write_fake_rails
      write_lockfile("    rails (8.0.0)\n")

      stdout, _stderr, status = run_hook

      expect([stdout, status.exitstatus]).to eq(['', 0])
      expect(rails_calls).to be_empty
    end

    it 'is a no-op when the project directory does not exist' do
      stdout, stderr, status = run_hook('CLAUDE_PROJECT_DIR' => File.join(app, 'missing'))

      expect([stdout, stderr, status.exitstatus]).to eq(['', '', 0])
    end
  end
end
