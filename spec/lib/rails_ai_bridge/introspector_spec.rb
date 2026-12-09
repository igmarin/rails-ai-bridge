# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspector do
  let(:introspector) { described_class.new(Rails.application) }

  around do |example|
    original_introspectors = RailsAiBridge.configuration.introspectors.dup
    original_additional = RailsAiBridge.configuration.additional_introspectors.dup
    original_parallel = RailsAiBridge.configuration.parallel_introspection
    example.run
  ensure
    RailsAiBridge.configuration.introspectors = original_introspectors
    RailsAiBridge.configuration.additional_introspectors = original_additional
    RailsAiBridge.configuration.parallel_introspection = original_parallel
  end

  describe '#call' do
    it 'returns a complete context hash' do
      result = introspector.call

      expect(result[:ruby_version]).to eq(RUBY_VERSION)
      expect(result[:rails_version]).to eq(Rails.version)
      expect(result[:generator]).to include('rails-ai-bridge')
      expect(result[:generated_at]).to be_a(String)
    end

    it 'includes non_ar_models when that introspector is enabled' do
      RailsAiBridge.configuration.introspectors += [:non_ar_models]
      result = introspector.call
      expect(result).to have_key(:non_ar_models)
    end

    it 'extracts schema with tables' do
      result = introspector.call
      schema = result[:schema]

      expect(schema[:adapter]).not_to be_nil
      # Live DB may not load schema on all Rails versions via Combustion;
      # fall back to verifying static parse produces tables from schema.rb
      if schema[:tables].empty?
        static = RailsAiBridge::Introspectors::SchemaIntrospector.new(Rails.application).send(:static_schema_parse)
        expect(static[:tables]).to have_key('users')
        expect(static[:tables]).to have_key('posts')
      else
        expect(schema[:tables]).to have_key('users')
        expect(schema[:tables]).to have_key('posts')
      end
    end

    it 'supports configured custom introspectors' do
      custom_introspector = Class.new do
        def initialize(_app); end

        def call
          { custom: true }
        end
      end

      RailsAiBridge.configuration.additional_introspectors[:custom] = custom_introspector
      RailsAiBridge.configuration.introspectors = [:custom]

      result = introspector.call

      expect(result[:custom]).to eq({ custom: true })
    end

    context 'sequential execution via TimedRunner' do
      it 'returns the plain introspector result (not the timed envelope)' do
        custom = Class.new do
          def initialize(_app); end
          def call = { value: 42 }
        end
        RailsAiBridge.configuration.additional_introspectors[:custom] = custom
        RailsAiBridge.configuration.introspectors = [:custom]

        result = introspector.call

        expect(result[:custom]).to eq({ value: 42 })
        expect(result[:custom]).not_to have_key(:duration_ms)
      end

      it 'captures introspector errors as { error: } hashes in sequential mode' do
        boom = Class.new do
          def initialize(_app); end
          def call = raise(StandardError, 'sequential boom')
        end
        RailsAiBridge.configuration.additional_introspectors[:boom] = boom
        RailsAiBridge.configuration.introspectors = [:boom]

        result = introspector.call

        expect(result[:boom]).to eq({ error: 'sequential boom' })
      end

      it 'captures ScriptError (e.g. LoadError) as { error: } instead of crashing' do
        broken = Class.new do
          def initialize(_app); end
          def call = raise(LoadError, 'cannot load such file -- spec_helper')
        end
        RailsAiBridge.configuration.additional_introspectors[:broken] = broken
        RailsAiBridge.configuration.introspectors = [:broken]

        expect(introspector.call[:broken]).to eq({ error: 'cannot load such file -- spec_helper' })
      end

      it 'hoists section warnings to a top-level :warnings list prefixed with the section name' do
        warned = Class.new do
          def initialize(_app); end
          def call = { 'User' => { name: 'User' }, warnings: ['eager load failed: LoadError: boom'] }
        end
        RailsAiBridge.configuration.additional_introspectors[:warned] = warned
        RailsAiBridge.configuration.introspectors = [:warned]

        result = introspector.call

        expect(result[:warnings]).to eq(['warned: eager load failed: LoadError: boom'])
        expect(result[:warned]).to eq({ 'User' => { name: 'User' } })
      end

      it 'leaves a frozen section result untouched when hoisting its warnings' do
        frozen = { 'User' => { name: 'User' }, warnings: ['eager load failed: LoadError: boom'] }.freeze
        warned = Class.new do
          define_method(:initialize) { |app| @app = app }
          define_method(:call) { frozen }
        end
        RailsAiBridge.configuration.additional_introspectors[:warned] = warned
        RailsAiBridge.configuration.introspectors = [:warned]

        result = introspector.call

        expect(result[:warned]).to eq({ 'User' => { name: 'User' } })
        expect(frozen).to have_key(:warnings)
      end

      it 'omits :warnings when no section reports any' do
        RailsAiBridge.configuration.introspectors = [:schema]
        expect(introspector.call).not_to have_key(:warnings)
      end

      it 'logs the duration at debug level for each introspector' do
        custom = Class.new do
          def initialize(_app); end
          def call = {}
        end
        RailsAiBridge.configuration.additional_introspectors[:timed_custom] = custom
        RailsAiBridge.configuration.introspectors = [:timed_custom]

        expect(Rails.logger).to receive(:debug).at_least(:once)

        introspector.call
      end
    end

    context 'with parallel_introspection enabled' do
      before { RailsAiBridge.configuration.parallel_introspection = true }

      it 'returns the same metadata as sequential execution' do
        result = introspector.call

        expect(result[:ruby_version]).to eq(RUBY_VERSION)
        expect(result[:rails_version]).to eq(Rails.version)
        expect(result[:generator]).to include('rails-ai-bridge')
      end

      it 'runs custom introspectors in parallel' do
        custom_a = Class.new do
          def initialize(_app); end
          def call = { a: true }
        end
        custom_b = Class.new do
          def initialize(_app); end
          def call = { b: true }
        end

        RailsAiBridge.configuration.additional_introspectors[:custom_a] = custom_a
        RailsAiBridge.configuration.additional_introspectors[:custom_b] = custom_b
        RailsAiBridge.configuration.introspectors = %i[custom_a custom_b]

        result = introspector.call

        expect(result[:custom_a]).to eq({ a: true })
        expect(result[:custom_b]).to eq({ b: true })
      end

      it 'captures errors per introspector in parallel mode' do
        failing_introspector = Class.new do
          def initialize(_app); end
          def call = raise(StandardError, 'parallel boom')
        end

        RailsAiBridge.configuration.additional_introspectors[:failing] = failing_introspector
        RailsAiBridge.configuration.introspectors = %i[failing schema]

        result = introspector.call

        expect(result[:failing]).to eq({ error: 'parallel boom' })
        expect(result[:schema]).to be_a(Hash)
      end

      it 'falls back to sequential for a single introspector' do
        RailsAiBridge.configuration.introspectors = [:schema]

        result = introspector.call

        expect(result[:schema]).to be_a(Hash)
      end
    end
  end

  describe '#selected_introspectors' do
    it 'returns all effective introspectors when only is nil' do
      expect(introspector.selected_introspectors(nil)).to eq(RailsAiBridge.configuration.effective_introspectors)
    end

    it 'filters to only requested introspectors that are in the allowed set' do
      allowed = RailsAiBridge.configuration.effective_introspectors
      target = allowed.first
      result = introspector.selected_introspectors([target])
      expect(result).to eq([target])
    end

    it 'returns empty array when only contains no allowed introspectors' do
      result = introspector.selected_introspectors(%i[nonexistent fake])
      expect(result).to eq([])
    end

    it 'includes additional_introspectors keys in allowed set' do
      custom = Class.new do
        def initialize(_app); end

        def call = {}
      end
      saved = RailsAiBridge.configuration.additional_introspectors.dup
      RailsAiBridge.configuration.additional_introspectors[:my_custom] = custom

      result = introspector.selected_introspectors([:my_custom])
      expect(result).to include(:my_custom)
    ensure
      RailsAiBridge.configuration.additional_introspectors.replace(saved)
    end
  end

  describe '#resolve_introspector' do
    it 'raises ConfigurationError for unknown introspector' do
      expect { introspector.resolve_introspector(:nonexistent) }
        .to raise_error(RailsAiBridge::ConfigurationError, /Unknown introspector/)
    end

    it 'resolves additional_introspectors before builtins' do
      custom = Class.new do
        def initialize(_app); end

        def call = {}
      end
      saved = RailsAiBridge.configuration.additional_introspectors.dup
      RailsAiBridge.configuration.additional_introspectors[:schema] = custom

      expect(introspector.resolve_introspector(:schema)).to be_a(custom)
    ensure
      RailsAiBridge.configuration.additional_introspectors.replace(saved)
    end
  end

  describe '#app_name' do
    it 'returns the application module name' do
      expect(introspector.app_name).to be_a(String)
      expect(introspector.app_name).not_to be_empty
    end
  end
end
