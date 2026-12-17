# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspectors::PathResolver do
  let(:fixture) do
    root_path = Dir.mktmpdir('rails-ai-bridge-path-resolver')
    root = Pathname.new(root_path)
    models_dir = root.join('domain/models')

    { root_path:, root:, models_dir: }
  end

  let(:app) do
    double(
      'Rails::Application',
      root: fixture[:root],
      paths: { 'app/models' => [models_dir.to_s] }
    )
  end
  let(:models_dir) { fixture[:models_dir] }
  let(:resolver) { described_class.new(app) }

  after { FileUtils.rm_rf(fixture[:root_path]) }

  before do
    FileUtils.mkdir_p(models_dir.join('billing'))
    File.write(models_dir.join('billing/account.rb'), 'class Billing::Account; end')
  end

  it 'resolves configured Rails path directories before conventional fallbacks' do
    expect(resolver.directories_for('app/models')).to eq([models_dir.to_s])
  end

  context 'when matches exceed the cap' do
    before do
      allow(RailsAiBridge).to receive(:configuration)
        .and_return(instance_double(RailsAiBridge::Configuration, max_files_per_path: 1))
      File.write(models_dir.join('other.rb'), 'class Other; end')
    end

    it 'keeps the first cap matches and warns once without absolute paths' do
      warnings = []
      allow(RailsAiBridge::SafeLogger).to receive(:warn) { |message| warnings << message }

      files = resolver.files_for('app/models', extension: 'rb')

      expect(files).to eq([models_dir.join('billing/account.rb').to_s])
      expect(warnings.size).to eq(1)
      expect(warnings.first).to include('PathResolver#glob_for')
      expect(warnings.first).to include('2 matches, kept the first 1 (max_files_per_path)')
      expect(warnings.first).not_to include(fixture[:root_path])
    end
  end

  context 'with overlapping configured roots' do
    let(:app) do
      double('Rails::Application', root: fixture[:root],
                                   paths: { 'app/models' => [models_dir.to_s, models_dir.join('billing').to_s] })
    end

    it 'returns each file once, so duplicates do not use up the file cap' do
      expect(resolver.glob_for('app/models', '**/*.rb')).to eq([models_dir.join('billing/account.rb').to_s])
    end
  end

  it 'finds files below configured Rails paths' do
    expect(resolver.existing_file_for('app/models', 'billing/account.rb')).to eq(
      models_dir.join('billing/account.rb').to_s
    )
  end

  it 'returns nil for a missing relative file without resolving realpath' do
    expect(resolver.existing_file_for('app/models', 'billing/missing.rb')).to be_nil
  end

  context 'when a symlink under a configured path points outside the app root' do
    let(:outside_dir) { Dir.mktmpdir('rails-ai-bridge-path-resolver-outside') }
    let(:outside_target) { File.join(outside_dir, 'secret.rb') }

    before do
      File.write(outside_target, 'class Secret; end')
      File.symlink(outside_target, models_dir.join('billing/secret.rb'))
    end

    after { FileUtils.rm_rf(outside_dir) }

    it 'does not return the outside target from existing_file_for' do
      expect(resolver.existing_file_for('app/models', 'billing/secret.rb')).to be_nil
    end

    it 'does not return the outside target from glob_for' do
      results = resolver.glob_for('app/models', '**/*.rb')

      expect(results).not_to include(outside_target)
      expect(results).not_to include(models_dir.join('billing/secret.rb').to_s)
      expect(results).to include(models_dir.join('billing/account.rb').to_s)
    end

    it 'still resolves a valid non-symlink file beside the escaping symlink' do
      expect(resolver.existing_file_for('app/models', 'billing/account.rb')).to eq(
        models_dir.join('billing/account.rb').to_s
      )
    end
  end

  context 'when a directory symlink under a configured path points outside the app root' do
    let(:outside_dir) { Dir.mktmpdir('rails-ai-bridge-path-resolver-outside-dir') }
    let(:outside_target) { File.join(outside_dir, 'secret.rb') }

    before do
      File.write(outside_target, 'class Secret; end')
      File.symlink(outside_dir, models_dir.join('leaked'))
    end

    after { FileUtils.rm_rf(outside_dir) }

    it 'does not return files reached through the directory symlink' do
      results = resolver.glob_for('app/models', '**/*.rb')

      expect(results).not_to include(outside_target)
      expect(results).not_to include(models_dir.join('leaked/secret.rb').to_s)
      expect(resolver.existing_file_for('app/models', 'leaked/secret.rb')).to be_nil
    end
  end

  it 'rejects traversal in glob patterns before reading the filesystem' do
    expect { resolver.glob_for('app/models', '../**/*.rb') }.to raise_error(
      ArgumentError,
      'pattern must be a safe relative path'
    )
  end

  it 'rejects absolute glob patterns before reading the filesystem' do
    expect { resolver.glob_for('app/models', '/tmp/**/*.rb') }.to raise_error(
      ArgumentError,
      'pattern must be a safe relative path'
    )
  end

  context 'when max_files_per_path is 3' do
    around do |example|
      original = RailsAiBridge.configuration.max_files_per_path
      RailsAiBridge.configuration.max_files_per_path = 3
      example.run
    ensure
      RailsAiBridge.configuration.max_files_per_path = original
    end

    before do
      %w[zebra.rb alpha.rb mid.rb].each do |name|
        File.write(models_dir.join(name), "class #{name.delete_suffix('.rb').capitalize}; end")
      end
    end

    it 'truncates glob_for results after a stable sort' do
      paths = resolver.glob_for('app/models', '**/*.rb')
      expected = [
        models_dir.join('alpha.rb').to_s,
        models_dir.join('billing/account.rb').to_s,
        models_dir.join('mid.rb').to_s
      ]

      expect(paths.size).to eq(3)
      expect(paths).to eq(expected)
    end

    it 'truncates files_for results after a stable sort' do
      paths = resolver.files_for('app/models', extension: 'rb')
      expected = [
        models_dir.join('alpha.rb').to_s,
        models_dir.join('billing/account.rb').to_s,
        models_dir.join('mid.rb').to_s
      ]

      expect(paths.size).to eq(3)
      expect(paths).to eq(expected)
    end

    it 'logs one warning naming the logical path, pattern, match count and cap when glob_for drops matches' do
      allow(Rails.logger).to receive(:warn)

      paths = resolver.glob_for('app/models', '**/*.rb')

      expect(paths).to eq([
                            models_dir.join('alpha.rb').to_s,
                            models_dir.join('billing/account.rb').to_s,
                            models_dir.join('mid.rb').to_s
                          ])
      expect(Rails.logger).to have_received(:warn).once.with(
        '[rails-ai-bridge] PathResolver#glob_for "app/models" "**/*.rb": 4 matches, kept the first 3 (max_files_per_path)'
      )
    end

    it 'does not warn when glob_for matches exactly the cap' do
      allow(Rails.logger).to receive(:warn)

      paths = resolver.glob_for('app/models', '*.rb')

      expect(paths.size).to eq(3)
      expect(Rails.logger).not_to have_received(:warn)
    end
  end

  it 'rejects traversal in relative file lookups' do
    expect { resolver.existing_file_for('app/models', '../secrets.yml') }.to raise_error(
      ArgumentError,
      'relative_file must be a safe relative path'
    )
  end

  it 'maps configured filesystem paths back to stable logical context paths' do
    expect(resolver.logical_file_path(models_dir.join('billing/account.rb'), logical_path: 'app/models')).to eq(
      'app/models/billing/account.rb'
    )
  end

  it 'falls back to conventional root-relative paths when no configured path exists' do
    expect(resolver.directories_for('app/controllers')).to eq([fixture[:root].join('app/controllers').to_s])
  end

  context 'when configured Rails paths raise unexpectedly' do
    let(:app) do
      double(
        'Rails::Application',
        root: fixture[:root],
        paths: path_registry
      )
    end
    let(:path_registry) do
      double('Rails paths').tap do |registry|
        allow(registry).to receive(:[]).with('app/models').and_raise(StandardError, 'boom')
      end
    end

    it 'logs and falls back to the conventional directory outside development' do
      allow(Rails.logger).to receive(:error)

      expect(resolver.directories_for('app/models')).to eq([fixture[:root].join('app/models').to_s])
      expect(Rails.logger).to have_received(:error).with(%r{failed to read path "app/models"})
    end
  end

  # Edge-case tests for the private helper classes. These are accessed via
  # Ruby's constant lookup since they are private_constant — the specs document
  # their behavior and guard against regressions in the path-safety surface.
  describe 'SafeRelativePath (private helper)' do
    let(:safe_relative_path) { described_class.const_get(:SafeRelativePath) }

    it 'normalizes backslashes to forward slashes' do
      expect(safe_relative_path.new('sub\\dir\\file.rb', argument_name: 'x').to_s).to eq('sub/dir/file.rb')
    end

    it 'rejects Windows-style absolute paths' do
      expect { safe_relative_path.new('C:/secrets.yml', argument_name: 'x').to_s }.to raise_error(ArgumentError)
    end

    it 'rejects empty paths' do
      expect { safe_relative_path.new('', argument_name: 'x').to_s }.to raise_error(ArgumentError)
    end

    it 'accepts a plain relative path' do
      expect(safe_relative_path.new('billing/account.rb', argument_name: 'x').to_s).to eq('billing/account.rb')
    end
  end

  describe 'SafeJoin (private helper)' do
    let(:safe_join) { described_class.const_get(:SafeJoin) }
    let(:base) { Dir.mktmpdir('safe-join') }

    after { FileUtils.rm_rf(base) }

    it 'joins a base directory and a relative file into an absolute path' do
      joined = safe_join.new(base, 'nested/file.rb').to_s
      expect(joined).to eq(File.expand_path(File.join(base, 'nested/file.rb')))
    end

    it 'raises when the joined path escapes the base directory via traversal' do
      expect { safe_join.new(base, '../../etc/passwd').to_s }.to raise_error(
        ArgumentError,
        /relative_file must stay within the resolved directory/
      )
    end
  end

  describe 'ConfiguredPathsError (private helper)' do
    let(:configured_paths_error) { described_class.const_get(:ConfiguredPathsError) }

    it 're-raises the original error in development' do
      error = StandardError.new('boom')
      allow(Rails).to receive(:env).and_return(double('env', development?: true))

      expect { configured_paths_error.new('app/models', error).fallback }.to raise_error(error)
    end

    it 'logs and returns an empty list outside development' do
      error = StandardError.new('boom')
      allow(Rails).to receive(:env).and_return(double('env', development?: false))
      allow(Rails.logger).to receive(:error)

      expect(configured_paths_error.new('app/models', error).fallback).to eq([])
      expect(Rails.logger).to have_received(:error).with(%r{failed to read path "app/models"})
    end

    it 'returns an empty list when the logger is nil' do
      error = StandardError.new('boom')
      allow(Rails).to receive_messages(env: double('env', development?: false), logger: nil)

      expect(configured_paths_error.new('app/models', error).fallback).to eq([])
    end

    it 'returns an empty list when Rails is not defined' do
      error = StandardError.new('boom')
      stub_const('Rails', nil)

      expect(configured_paths_error.new('app/models', error).fallback).to eq([])
    end
  end

  context 'when a configured path returns a value that is not an array' do
    let(:app) do
      double(
        'Rails::Application',
        root: fixture[:root],
        paths: paths_registry
      )
    end
    let(:paths_registry) do
      double('Rails paths').tap do |registry|
        allow(registry).to receive(:[]).with('app/models').and_return('app/models')
      end
    end

    it 'treats the value as a single relative path' do
      expect(resolver.directories_for('app/models')).to eq([fixture[:root].join('app/models').to_s])
    end
  end

  context 'when a resolved directory does not exist' do
    it 'returns no files from glob_for' do
      expect(resolver.glob_for('app/controllers', '**/*.rb')).to eq([])
    end

    it 'returns no files from files_for' do
      expect(resolver.files_for('app/controllers', extension: 'rb')).to eq([])
    end
  end

  context 'when logical_file_path is given a path outside any configured directory' do
    it 'returns the root-relative path for paths within the app root' do
      expect(resolver.logical_file_path(fixture[:root].join('lib/models/user.rb'), logical_path: 'app/models')).to eq(
        'lib/models/user.rb'
      )
    end

    it 'returns the basename for paths outside the app root' do
      expect(resolver.logical_file_path('/tmp/outside/user.rb', logical_path: 'app/models')).to eq('user.rb')
    end
  end

  context 'when max_files_per_path is nil' do
    around do |example|
      original = RailsAiBridge.configuration.max_files_per_path
      RailsAiBridge.configuration.max_files_per_path = nil
      example.run
    ensure
      RailsAiBridge.configuration.max_files_per_path = original
    end

    it 'falls back to the shared default' do
      expect(resolver.send(:max_files_per_path)).to eq(RailsAiBridge::Config::Introspection::DEFAULT_MAX_FILES_PER_PATH)
      expect(resolver.files_for('app/models', extension: 'rb').size).to eq(1)
    end
  end

  context 'when RailsAiBridge.configuration is nil' do
    it 'falls back to the shared default' do
      allow(RailsAiBridge).to receive(:configuration).and_return(nil)

      expect(resolver.send(:max_files_per_path)).to eq(RailsAiBridge::Config::Introspection::DEFAULT_MAX_FILES_PER_PATH)
      expect(resolver.files_for('app/models', extension: 'rb').size).to eq(1)
    end
  end

  describe 'real_root_for (private helper)' do
    it 'returns nil when the root does not exist' do
      expect(resolver.send(:real_root_for, fixture[:root].join('nope').to_s)).to be_nil
    end

    it 'returns nil when File.realpath raises ENOENT' do
      allow(File).to receive(:exist?).and_return(true)
      allow(File).to receive(:realpath).and_raise(Errno::ENOENT)
      begin
        expect(resolver.send(:real_root_for, fixture[:root].to_s)).to be_nil
      ensure
        allow(File).to receive(:exist?).and_call_original
        allow(File).to receive(:realpath).and_call_original
      end
    end
  end

  describe 'path_inside_real_root? (private helper)' do
    it 'returns false when the root does not exist' do
      expect(
        resolver.send(:path_inside_real_root?, '/tmp/x', fixture[:root].join('nope').to_s)
      ).to be false
    end
  end

  describe 'contained_existing_path? (private helper)' do
    it 'returns false when File.realpath raises ENOENT' do
      allow(File).to receive(:exist?).and_return(true)
      allow(File).to receive(:realpath).and_raise(Errno::ENOENT)
      begin
        expect(resolver.send(:contained_existing_path?, fixture[:root].to_s, fixture[:root].to_s)).to be false
      ensure
        allow(File).to receive(:exist?).and_call_original
        allow(File).to receive(:realpath).and_call_original
      end
    end
  end
end
