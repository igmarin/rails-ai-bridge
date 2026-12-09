# frozen_string_literal: true

require 'spec_helper'
require 'securerandom'

RSpec.describe RailsAiBridge::Introspectors::NonArModelsIntrospector do
  let(:introspector) { described_class.new(Rails.application) }

  describe '#call' do
    context 'when app/models contains non-ActiveRecord classes' do
      it 'returns a list including plain Ruby classes under app/models' do
        result = introspector.call
        expect(result).not_to have_key(:error)
        names = (result[:non_ar_models] || []).pluck(:name)
        expect(names).to include('OrderCalculator')
      end

      it 'tags entries as POJO/Service with correct structure' do
        result = introspector.call
        row = result[:non_ar_models].find { |h| h[:name] == 'OrderCalculator' }
        expect(row[:tag]).to eq('POJO/Service')
        expect(row[:relative_path]).to eq('app/models/order_calculator.rb')
        expect(row).to have_key(:name)
      end

      it 'returns entries sorted by name' do
        result = introspector.call
        entries = result[:non_ar_models]
        names = entries.pluck(:name)
        expect(names).to eq(names.sort)
      end
    end

    context 'when app/models directory does not exist' do
      before do
        allow(Dir).to receive(:exist?).with("#{introspector.instance_variable_get(:@root)}/app/models").and_return(false)
      end

      it 'returns empty non_ar_models array' do
        allow(Rails.application).to receive(:eager_load!)
        result = introspector.call
        expect(result).to eq({ non_ar_models: [] })
      end

      it 'keeps eager-load warnings' do
        allow(Rails.application.config).to receive(:eager_load).and_return(false)
        allow(Rails.application).to receive(:eager_load!).and_raise(LoadError, 'cannot load such file -- broken')

        expect(introspector.call).to eq(non_ar_models: [], warnings: ['eager load failed: LoadError: cannot load such file -- broken'])
      end
    end

    context 'when ActiveRecord is not defined' do
      before do
        hide_const('ActiveRecord')
      end

      it 'returns a list of non-AR models without raising NameError' do
        result = introspector.call
        expect(result).not_to have_key(:error)
        expect(result[:non_ar_models]).to be_an(Array)
      end
    end

    context 'when app/models is configured to a custom directory' do
      let(:custom_context) do
        root_path = Dir.mktmpdir('rails-ai-bridge-non-ar-paths')
        root = Pathname.new(root_path)
        models_dir = root.join('domain/models')
        app = double(
          'Rails::Application',
          root:,
          config: double(eager_load: true),
          eager_load!: nil,
          paths: { 'app/models' => [models_dir.to_s] }
        )

        {
          root_path: root_path,
          models_dir: models_dir,
          introspector: described_class.new(app),
          constant_name: "BillingPolicy#{SecureRandom.hex(4)}"
        }
      end

      after do
        Object.send(:remove_const, custom_context[:constant_name]) if Object.const_defined?(custom_context[:constant_name], false) # rubocop:disable RSpec/RemoveConst
        FileUtils.rm_rf(custom_context[:root_path])
      end

      before do
        FileUtils.mkdir_p(custom_context[:models_dir])
        File.write(custom_context[:models_dir].join('billing_policy.rb'), <<~RUBY)
          class #{custom_context[:constant_name]}
          end
        RUBY
        load custom_context[:models_dir].join('billing_policy.rb')
      end

      it 'discovers non-ActiveRecord classes from the configured models path' do
        result = custom_context[:introspector].call

        expect(result).not_to have_key(:error)
        expect(result[:non_ar_models]).to include(
          a_hash_including(
            name: custom_context[:constant_name],
            relative_path: 'app/models/billing_policy.rb',
            tag: 'POJO/Service'
          )
        )
      end
    end

    context 'when the app eager load raises a ScriptError (#373)' do
      before do
        allow(Rails.application.config).to receive(:eager_load).and_return(false)
        allow(Rails.application).to receive(:eager_load!).and_raise(SyntaxError, 'app/helpers/broken.rb:3: syntax error')
      end

      it 'falls back to the model directories and keeps non-AR classes' do
        names = introspector.call[:non_ar_models].pluck(:name)
        expect(names).to include('OrderCalculator')
      end

      it 'adds a warning naming the error class' do
        expect(introspector.call[:warnings]).to eq(['eager load failed: SyntaxError: app/helpers/broken.rb:3: syntax error'])
      end
    end

    context 'when eager loading fails' do
      before do
        # Mock the eager_load! method to raise an error
        allow(introspector).to receive(:eager_load!).and_raise(StandardError.new('Load failed'))
      end

      it 'handles errors gracefully and returns error hash' do
        result = introspector.call
        expect(result).to have_key(:error)
        expect(result[:error]).to be_a(String)
      end

      it 'sanitizes error messages to prevent path disclosure' do
        # Test with file path in error message
        allow(introspector).to receive(:eager_load!)
          .and_raise(StandardError.new('Failed to load /path/to/secret/file'))

        result = introspector.call
        expect(result[:error]).to eq('Failed to load /[REDACTED]')
        expect(result[:error]).not_to include('/path/to/secret/file')
      end

      it 'truncates long error messages' do
        long_message = 'a' * 250 # 250 character error message
        allow(introspector).to receive(:eager_load!)
          .and_raise(StandardError.new(long_message))

        result = introspector.call
        expect(result[:error].length).to be <= 200
        expect(result[:error]).to end_with('...')
      end
    end
  end

  describe '#collect_entries' do
    context 'security boundaries' do
      it 'filters classes to app/models directory only' do
        result = introspector.call
        entries = result[:non_ar_models] || []

        # All entries should be within app/models
        entries.each do |entry|
          expect(entry[:relative_path]).to start_with('app/models/')
        end
      end

      it 'validates class names before processing' do
        result = introspector.call
        entries = result[:non_ar_models] || []

        # All entries should have valid Ruby class names
        entries.each do |entry|
          name = entry[:name]
          expect(name).to match(/\A[A-Z][A-Za-z0-9_:]*\z/)
          expect(name).not_to include('.')
          expect(name).not_to be_nil
          expect(name).not_to be_empty
        end
      end

      it 'excludes ActiveRecord classes' do
        result = introspector.call
        entries = result[:non_ar_models] || []
        names = entries.pluck(:name)

        # Should not include any ActiveRecord models
        ar_models = ActiveRecord::Base.descendants.map(&:name)
        ar_models.compact!

        names.each do |name|
          expect(ar_models).not_to include(name)
        end
      end
    end
  end

  describe '#initialize' do
    it 'stores application root and app reference' do
      app = double('Rails::Application', root: '/path/to/app')
      introspector = described_class.new(app)

      expect(introspector.instance_variable_get(:@app)).to eq(app)
      expect(introspector.instance_variable_get(:@root)).to eq('/path/to/app')
    end
  end

  describe '#sanitize_error_message' do
    it 'returns default message when input is nil' do
      expect(introspector.sanitize_error_message(nil)).to eq('Introspection failed')
    end

    it 'returns default message when input is empty' do
      expect(introspector.sanitize_error_message('')).to eq('Introspection failed')
    end

    it 'returns sanitized message unchanged when under 200 chars' do
      expect(introspector.sanitize_error_message('short error')).to eq('short error')
    end
  end

  describe '#safe_to_process? (private)' do
    it 'returns false for class with blank name' do
      klass = Class.new
      allow(klass).to receive(:name).and_return(nil)
      expect(introspector.send(:safe_to_process?, klass)).to be false
    end

    it 'returns false for class with dot in name' do
      klass = double('Class', name: 'Foo.Bar')
      expect(introspector.send(:safe_to_process?, klass)).to be false
    end

    it 'returns false for class with invalid name pattern' do
      klass = double('Class', name: 'lower_case')
      expect(introspector.send(:safe_to_process?, klass)).to be false
    end

    it 'returns true for valid non-AR class' do
      klass = double('Class', name: 'MyService')
      allow(klass).to receive(:<).with(ActiveRecord::Base).and_return(false)
      expect(introspector.send(:safe_to_process?, klass)).to be true
    end
  end

  describe '#collect_entry error handling (private)' do
    it 'logs error and continues when collect_entry raises' do
      bad_klass = double('BadClass', name: 'BadClass')
      allow(introspector).to receive(:safe_to_process?).and_raise(StandardError, 'processing error')

      entries = {}
      context = described_class
                .const_get(:CollectionContext).new(models_root: '/fake/root', rows: entries)

      expect { introspector.send(:collect_entry, bad_klass, context) }.not_to raise_error
    end
  end

  describe '#record_if_non_ar_model (private)' do
    it 'skips classes with blank name' do
      klass = double('Class', name: nil)
      context = double('CollectionContext')
      expect(introspector.send(:record_if_non_ar_model, klass, context)).to be_nil
    end

    it 'skips classes with dot in name' do
      klass = double('Class', name: 'Foo.Bar')
      context = double('CollectionContext')
      expect(introspector.send(:record_if_non_ar_model, klass, context)).to be_nil
    end

    it 'skips classes with invalid name pattern' do
      klass = double('Class', name: 'invalid_name')
      context = double('CollectionContext')
      expect(introspector.send(:record_if_non_ar_model, klass, context)).to be_nil
    end

    it 'skips when const_source_location returns nil' do
      klass = double('Class', name: 'NonexistentClass')
      allow(klass).to receive(:<).with(ActiveRecord::Base).and_return(false)
      allow(Object).to receive(:const_source_location).with('NonexistentClass').and_return([])
      context = double('CollectionContext', models_root: '/fake', rows: {})
      expect(introspector.send(:record_if_non_ar_model, klass, context)).to be_nil
    end

    it 'skips when path does not start with models_root' do
      klass = double('Class', name: 'OutsideClass')
      allow(klass).to receive(:<).with(ActiveRecord::Base).and_return(false)
      allow(Object).to receive(:const_source_location).with('OutsideClass').and_return(['/other/path/file.rb'])
      context = double('CollectionContext', models_root: '/app/models', rows: {})
      expect(introspector.send(:record_if_non_ar_model, klass, context)).to be_nil
    end
  end

  describe '#safe_const_source_location (private)' do
    it 'returns nil on ArgumentError' do
      allow(Object).to receive(:const_source_location).and_raise(ArgumentError)
      expect(introspector.send(:safe_const_source_location, 'Foo')).to be_nil
    end

    it 'returns nil on NameError' do
      allow(Object).to receive(:const_source_location).and_raise(NameError)
      expect(introspector.send(:safe_const_source_location, 'Foo')).to be_nil
    end
  end
end
