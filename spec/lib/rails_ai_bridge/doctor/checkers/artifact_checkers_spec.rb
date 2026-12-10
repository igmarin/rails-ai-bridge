# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'fileutils'

# Non-pass branches of the doctor checkers that have no dedicated spec file.
RSpec.shared_examples 'a doctor checker reporting a missing artifact' do |status:, name:, message:, fix:|
  it "reports #{status} with its fix message" do
    expect(described_class.new(app).call).to eq(
      RailsAiBridge::Doctor::Check.new(name: name, status: status, message: message, fix: fix)
    )
  end
end

RSpec.describe 'Doctor checkers without a dedicated spec' do
  let(:tmpdir) { Dir.mktmpdir }
  let(:app) { instance_double(Rails::Application, root: Pathname.new(tmpdir)) }

  after { FileUtils.remove_entry(tmpdir) }

  def mkdir(relative) = FileUtils.mkdir_p(File.join(tmpdir, relative))

  describe RailsAiBridge::Doctor::Checkers::ContextFilesChecker do
    it_behaves_like 'a doctor checker reporting a missing artifact',
                    status: :warn, name: 'Bridge files', message: 'No bridge files generated yet',
                    fix: 'Run `rails ai:bridge` to generate them'
  end

  {
    RailsAiBridge::Doctor::Checkers::ControllersChecker => [
      'app/controllers', 'Controllers', 'No controller files found in app/controllers/',
      'Generate controllers with `rails generate controller`'
    ],
    RailsAiBridge::Doctor::Checkers::I18nChecker => [
      'config/locales', 'I18n', 'No locale files found in config/locales/',
      'Add locale files for internationalization support'
    ],
    RailsAiBridge::Doctor::Checkers::MigrationsChecker => [
      'db/migrate', 'Migrations', 'No migrations found in db/migrate/',
      'Run `rails generate migration` to create one'
    ],
    RailsAiBridge::Doctor::Checkers::ModelsChecker => [
      'app/models', 'Models', 'No model files found in app/models/',
      'Generate models with `rails generate model`'
    ],
    RailsAiBridge::Doctor::Checkers::ViewsChecker => [
      'app/views/empty_subdir', 'Views', 'No view files found in app/views/',
      'Views are generated alongside controllers'
    ]
  }.each do |checker_class, (dir, check_name, check_message, check_fix)|
    describe checker_class do
      context 'when the directory is missing' do
        it_behaves_like 'a doctor checker reporting a missing artifact',
                        status: :warn, name: check_name, message: check_message, fix: check_fix
      end

      context "when #{dir} exists but holds no matching file" do
        before { mkdir(dir) }

        it_behaves_like 'a doctor checker reporting a missing artifact',
                        status: :warn, name: check_name, message: check_message, fix: check_fix
      end
    end
  end

  describe RailsAiBridge::Doctor::Checkers::RipgrepChecker do
    context 'when rg is not on PATH' do
      before { allow(Open3).to receive(:capture2).with('rg', '--version').and_raise(Errno::ENOENT) }

      it_behaves_like 'a doctor checker reporting a missing artifact',
                      status: :warn, name: 'ripgrep',
                      message: 'ripgrep not installed (code search will use slower Ruby fallback)',
                      fix: 'Install with `brew install ripgrep` or `apt install ripgrep`'
    end

    context 'when rg exits unsuccessfully' do
      before do
        allow(Open3).to receive(:capture2).with('rg', '--version')
                                          .and_return(['', instance_double(Process::Status, success?: false)])
      end

      it_behaves_like 'a doctor checker reporting a missing artifact',
                      status: :warn, name: 'ripgrep',
                      message: 'ripgrep not installed (code search will use slower Ruby fallback)',
                      fix: 'Install with `brew install ripgrep` or `apt install ripgrep`'
    end
  end

  describe RailsAiBridge::Doctor::Checkers::RoutesChecker do
    it_behaves_like 'a doctor checker reporting a missing artifact',
                    status: :fail, name: 'Routes', message: 'config/routes.rb not found',
                    fix: "Ensure you're in a Rails app root directory"
  end

  describe RailsAiBridge::Doctor::Checkers::BridgeMetadataChecker do
    before { allow(RailsAiBridge::Resources).to receive(:resource_definitions).and_return({}) }

    it_behaves_like 'a doctor checker reporting a missing artifact',
                    status: :fail, name: 'Bridge metadata', message: 'rails://bridge/meta resource is missing',
                    fix: 'Register the bridge metadata resource in `RailsAiBridge::Resources`'
  end

  describe RailsAiBridge::Doctor::Checkers::McpBuildableChecker do
    before do
      server = instance_double(RailsAiBridge::Server)
      allow(server).to receive(:build).and_raise(StandardError, 'boom')
      allow(RailsAiBridge::Server).to receive(:new).and_return(server)
    end

    it_behaves_like 'a doctor checker reporting a missing artifact',
                    status: :fail, name: 'MCP server', message: 'MCP server failed to build: boom',
                    fix: 'Check mcp gem installation: `bundle info mcp`'
  end
end
