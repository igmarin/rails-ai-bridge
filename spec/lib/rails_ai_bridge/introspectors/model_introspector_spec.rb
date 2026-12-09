# frozen_string_literal: true

require 'spec_helper'

# Ensure test app models are loaded
require File.join(Rails.application.root.to_s, 'app/models/application_record.rb')
require File.join(Rails.application.root.to_s, 'app/models/user.rb')
require File.join(Rails.application.root.to_s, 'app/models/post.rb')
require File.join(Rails.application.root.to_s, 'app/models/category.rb')
require File.join(Rails.application.root.to_s, 'app/models/categorization.rb')
require File.join(Rails.application.root.to_s, 'app/models/group.rb')
require File.join(Rails.application.root.to_s, 'app/models/membership.rb')

RSpec.describe RailsAiBridge::Introspectors::ModelIntrospector do
  let(:introspector) { described_class.new(Rails.application) }

  describe '#call' do
    subject(:result) { introspector.call }

    it 'discovers User and Post models' do
      expect(result).to have_key('User')
      expect(result).to have_key('Post')
    end

    it 'extracts User associations' do
      assocs = result['User'][:associations]
      expect(assocs).to include(a_hash_including(name: 'posts', type: 'has_many'))
    end

    it 'extracts Post associations' do
      assocs = result['Post'][:associations]
      expect(assocs).to include(a_hash_including(name: 'user', type: 'belongs_to'))
    end

    it 'extracts validations' do
      vals = result['User'][:validations]
      expect(vals).to include(a_hash_including(kind: 'presence', attributes: ['email']))
    end

    it 'extracts scopes from source files' do
      expect(result['User'][:scopes]).to include('active', 'admins')
      expect(result['Post'][:scopes]).to include('published', 'recent')
    end

    it 'extracts enums with values' do
      expect(result['User'][:enums]).to have_key('role')
      expect(result['User'][:enums]['role']).to contain_exactly('member', 'admin')
    end

    it 'extracts table names' do
      expect(result['User'][:table_name]).to eq('users')
      expect(result['Post'][:table_name]).to eq('posts')
    end

    it 'includes semantic_tier and semantic_tier_reason' do
      expect(result['Categorization'][:semantic_tier]).to eq('pure_join')
      expect(result['Membership'][:semantic_tier]).to eq('rich_join')
      expect(result['Post'][:semantic_tier]).to eq('supporting')
      expect(result['User'][:semantic_tier]).to eq('supporting')
      expect(result['Categorization'][:semantic_tier_reason]).to be_a(String)
    end

    context 'with core_models configured' do
      after { RailsAiBridge.configuration.core_models.clear }

      it 'tags configured models as core_entity' do
        RailsAiBridge.configuration.core_models << 'User'
        data = described_class.new(Rails.application).call['User']
        expect(data[:semantic_tier]).to eq('core_entity')
      end
    end

    it 'extracts concerns as array' do
      expect(result['User'][:concerns]).to be_an(Array)
    end

    it 'extracts class_methods as array' do
      expect(result['User'][:class_methods]).to be_an(Array)
    end

    it 'extracts instance_methods as array' do
      expect(result['User'][:instance_methods]).to be_an(Array)
    end

    context 'with excluded_tables configured' do
      subject(:result) { described_class.new(Rails.application).call }

      before { RailsAiBridge.configuration.excluded_tables << 'users' }
      after  { RailsAiBridge.configuration.excluded_tables.clear }

      it 'omits models whose table is excluded' do
        expect(result).not_to have_key('User')
      end

      it 'still returns models whose table is not excluded' do
        expect(result).to have_key('Post')
      end
    end

    context 'with glob excluded_tables pattern' do
      subject(:result) { described_class.new(Rails.application).call }

      before { RailsAiBridge.configuration.excluded_tables << 'post*' }
      after  { RailsAiBridge.configuration.excluded_tables.clear }

      it 'omits models matching the glob' do
        expect(result).not_to have_key('Post')
      end

      it 'keeps models not matching the glob' do
        expect(result).to have_key('User')
      end
    end
  end

  describe '#call with excluded_models configured' do
    subject(:result) { described_class.new(Rails.application).call }

    let!(:saved_excluded) { RailsAiBridge.configuration.excluded_models.dup }

    before do
      RailsAiBridge.configuration.excluded_models << 'User'
    end

    after { RailsAiBridge.configuration.excluded_models.replace(saved_excluded) }

    it 'omits excluded models by name' do
      expect(result).not_to have_key('User')
      expect(result).to have_key('Post')
    end
  end

  describe 'error handling in #call' do
    it 'captures per-model errors as { error: } hashes' do
      bad_model = double('BadModel', name: 'BadModel', table_name: 'bad_models',
                                     abstract_class?: false, ancestors: [],
                                     validators: [], defined_enums: {})
      allow(bad_model).to receive(:respond_to?).with(:defined_enums).and_return(true)
      allow(introspector).to receive(:discover_models).and_return([bad_model])
      allow(introspector).to receive(:extract_model_details).and_raise(StandardError, 'model boom')

      result = introspector.call
      expect(result['BadModel']).to eq({ error: 'model boom' })
    end
  end

  describe 'eager load failures in #call' do
    let(:failing_app) do
      double('Rails::Application', root: Rails.application.root,
                                   paths: Rails.application.paths,
                                   config: double('Rails::Configuration', eager_load: false))
    end

    {
      'StandardError' => NameError.new('uninitialized constant Broken'),
      'LoadError (ScriptError)' => LoadError.new("cannot load such file -- spec_helper\nbacktrace noise"),
      'SyntaxError (ScriptError)' => SyntaxError.new('app/helpers/broken.rb:3: syntax error')
    }.each do |kind, error|
      context "when eager_load! raises #{kind}" do
        before { allow(failing_app).to receive(:eager_load!).and_raise(error) }

        it 'does not raise and keeps the models that are loadable' do
          result = described_class.new(failing_app).call
          expect(result).to include('User', 'Post')
        end

        it 'adds a warnings entry naming the error class and first message line' do
          result = described_class.new(failing_app).call
          expect(result[:warnings]).to eq(["eager load failed: #{error.class}: #{error.message.lines.first.chomp}"])
        end
      end
    end

    it 'redacts credentials quoted in the error message' do
      allow(failing_app).to receive(:eager_load!)
        .and_raise(SyntaxError, "app/models/broken.rb:3: syntax error near password: 'hunter2'")

      warning = described_class.new(failing_app).call[:warnings].first

      expect(warning).to start_with('eager load failed: SyntaxError:')
      expect(warning).not_to include('hunter2')
    end

    it 'falls back to eager-loading the model directories' do
      allow(failing_app).to receive(:eager_load!).and_raise(LoadError, 'boom')
      loader = instance_double(Zeitwerk::Loader)
      allow(Rails.autoloaders).to receive(:main).and_return(loader)
      allow(loader).to receive(:eager_load_dir)

      described_class.new(failing_app).call

      expect(loader).to have_received(:eager_load_dir).with(Rails.root.join('app/models').to_s)
    end

    it 'omits the warnings key when eager loading succeeds' do
      allow(failing_app).to receive(:eager_load!)
      expect(described_class.new(failing_app).call).not_to have_key(:warnings)
    end
  end

  describe 'extract_scopes edge cases' do
    it 'returns empty array when source path is nil' do
      model = double('Model', name: 'Nonexistent')
      expect(introspector.send(:extract_scopes, model)).to eq([])
    end

    it 'returns empty array on file read error' do
      model = double('Model', name: 'User')
      allow(introspector).to receive(:model_source_path).and_return('/fake/path.rb')
      allow(File).to receive(:exist?).and_call_original
      allow(File).to receive(:exist?).with('/fake/path.rb').and_return(true)
      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:read).with('/fake/path.rb').and_raise(StandardError, 'read error')
      expect(introspector.send(:extract_scopes, model)).to eq([])
    end
  end

  describe 'extract_enums edge cases' do
    it 'returns empty hash when model does not respond to defined_enums' do
      model = double('Model')
      allow(model).to receive(:respond_to?).with(:defined_enums).and_return(false)
      expect(introspector.send(:extract_enums, model)).to eq({})
    end
  end

  describe 'sanitize_options' do
    it 'rejects Proc and Regexp values and stringifies the rest' do
      options = { if: -> { true }, unless: /admin/, message: 'hello', allow_nil: true }
      result = introspector.send(:sanitize_options, options)
      expect(result).to eq({ message: 'hello', allow_nil: 'true' })
      expect(result).not_to have_key(:if)
      expect(result).not_to have_key(:unless)
    end
  end

  describe '#extract_source_macros (private)' do
    let(:fixture_model) { Rails.root.join('app/models/employee.rb').to_s }
    let(:fake_model) { double(name: 'Employee') }

    after { FileUtils.rm_f(fixture_model) }

    context 'with all supported macros' do
      subject(:macros) { introspector.send(:extract_source_macros, fake_model) }

      before do
        File.write(fixture_model, <<~RUBY)
          class Employee < ApplicationRecord
            has_secure_password
            encrypts :ssn, :secret_code
            normalizes :email, :name, with: ->(val) { val.strip.downcase }
            has_one_attached :avatar
            has_many_attached :documents
            has_rich_text :bio
            broadcasts_to :company
            generates_token_for :email_verification
            serialize :preferences
            store :settings, accessors: [:theme, :language]
            delegate :company_name, to: :company
            delegate_missing_to :profile
          end
        RUBY
      end

      it 'detects has_secure_password' do
        expect(macros[:has_secure_password]).to be true
      end

      it 'detects encrypts with multiple attributes' do
        expect(macros[:encrypts]).to contain_exactly('ssn', 'secret_code')
      end

      it 'detects normalizes with multiple attributes' do
        expect(macros[:normalizes]).to contain_exactly('email', 'name')
      end

      it 'detects has_one_attached' do
        expect(macros[:has_one_attached]).to eq(['avatar'])
      end

      it 'detects has_many_attached' do
        expect(macros[:has_many_attached]).to eq(['documents'])
      end

      it 'detects has_rich_text' do
        expect(macros[:has_rich_text]).to eq(['bio'])
      end

      it 'detects broadcasts' do
        expect(macros[:broadcasts]).to include('broadcasts_to')
      end

      it 'detects generates_token_for' do
        expect(macros[:generates_token_for]).to eq(['email_verification'])
      end

      it 'detects serialize' do
        expect(macros[:serialize]).to eq(['preferences'])
      end

      it 'detects store' do
        expect(macros[:store]).to eq(['settings'])
      end

      it 'detects delegate with target' do
        expect(macros[:delegations]).to be_an(Array)
        delegation = macros[:delegations].find { |d| d[:to] == 'company' }
        expect(delegation).not_to be_nil
        expect(delegation[:methods]).to include('company_name')
      end

      it 'detects delegate_missing_to' do
        expect(macros[:delegate_missing_to]).to eq('profile')
      end
    end

    context 'with single-attribute macros' do
      subject(:macros) { introspector.send(:extract_source_macros, fake_model) }

      before do
        File.write(fixture_model, <<~RUBY)
          class Employee < ApplicationRecord
            normalizes :email, with: ->(e) { e.strip }
            encrypts :ssn
          end
        RUBY
      end

      it 'handles single normalizes attribute' do
        expect(macros[:normalizes]).to eq(['email'])
      end

      it 'handles single encrypts attribute' do
        expect(macros[:encrypts]).to eq(['ssn'])
      end
    end

    context 'with no macros' do
      subject(:macros) { introspector.send(:extract_source_macros, fake_model) }

      before do
        File.write(fixture_model, <<~RUBY)
          class Employee < ApplicationRecord
          end
        RUBY
      end

      it 'returns empty hash' do
        expect(macros).to eq({})
      end
    end

    context 'when source file does not exist' do
      subject(:macros) { introspector.send(:extract_source_macros, fake_model) }

      it 'returns empty hash' do
        expect(macros).to eq({})
      end
    end

    context 'when app/models is configured to a custom directory' do
      let(:custom_context) do
        root_path = Dir.mktmpdir('rails-ai-bridge-model-paths')
        root = Pathname.new(root_path)
        models_dir = root.join('domain/models')
        app = double('Rails::Application', root:, paths: { 'app/models' => [models_dir.to_s] },
                                           config: double('Rails::Configuration', eager_load: true), eager_load!: nil)

        {
          root_path:,
          models_dir:,
          introspector: described_class.new(app),
          model: double(name: 'Billing::Account')
        }
      end

      after { FileUtils.rm_rf(custom_context[:root_path]) }

      before do
        FileUtils.mkdir_p(custom_context[:models_dir].join('billing'))
        File.write(custom_context[:models_dir].join('billing/account.rb'), <<~RUBY)
          class Billing::Account < ApplicationRecord
            scope :billable, -> { where(active: true) }
            encrypts :token
          end
        RUBY
      end

      it 'reads source-derived metadata from the configured models path' do
        expect(custom_context[:introspector].send(:extract_scopes, custom_context[:model])).to include('billable')
        expect(custom_context[:introspector].send(:extract_source_macros, custom_context[:model])).to include(encrypts: ['token'])
      end
    end
  end
end
