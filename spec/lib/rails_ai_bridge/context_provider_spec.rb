# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::ContextProvider do
  let(:app) { Rails.application }
  let(:fingerprint) { 'fingerprint-1' }
  let(:context) { { schema: { tables: {} } } }

  before do
    described_class.reset!
  end

  after do
    described_class.reset!
  end

  describe '.reset!' do
    it 'reinitializes the synchronization mutex used by the cache' do
      described_class.reset!

      mutex = described_class.instance_variable_get(:@mutex)

      expect(mutex).to be_a(Mutex)
    end
  end

  describe '.fetch' do
    it 'builds context on first request' do
      allow(RailsAiBridge).to receive(:introspect).with(app).and_return(context)
      allow(RailsAiBridge::Fingerprinter).to receive(:snapshot).with(app).and_return(fingerprint)

      result = described_class.fetch(app)

      expect(result).to eq(context)
      expect(RailsAiBridge).to have_received(:introspect).with(app).once
    end

    it 'reuses cached context while ttl is valid and fingerprint is unchanged' do
      allow(RailsAiBridge).to receive(:introspect).with(app).and_return(context)
      allow(RailsAiBridge::Fingerprinter).to receive(:snapshot).with(app).and_return(fingerprint)

      first = described_class.fetch(app)
      second = described_class.fetch(app)

      expect(first).to eq(context)
      expect(second).to eq(context)
      expect(RailsAiBridge).to have_received(:introspect).with(app).once
    end

    it 'rebuilds context when the fingerprint changes before ttl expiry' do
      allow(RailsAiBridge).to receive(:introspect).with(app).and_return(context, { routes: { total_routes: 3 } })
      allow(RailsAiBridge::Fingerprinter).to receive(:snapshot).with(app).and_return('fingerprint-1', 'fingerprint-2')

      first = described_class.fetch(app)

      # Invalidate fingerprint cache so the next fetch sees the new fingerprint
      RailsAiBridge::Fingerprinter::CachedSnapshot.invalidate!(app)
      second = described_class.fetch(app)

      expect(first).to eq(context)
      expect(second).to eq({ routes: { total_routes: 3 } })
      expect(RailsAiBridge).to have_received(:introspect).with(app).twice
      expect(RailsAiBridge::Fingerprinter).to have_received(:snapshot).with(app).twice
    end

    it 'rebuilds context when the introspector selection changes before ttl expiry' do
      allow(RailsAiBridge).to receive(:introspect).with(app).and_return(context, { routes: {} })
      allow(RailsAiBridge::Fingerprinter).to receive(:snapshot).with(app).and_return(fingerprint)
      original = RailsAiBridge.configuration.introspectors.dup

      described_class.fetch(app)
      RailsAiBridge.configuration.introspectors = original - [:schema]
      second = described_class.fetch(app)

      expect(second).to eq({ routes: {} })
      expect(RailsAiBridge).to have_received(:introspect).with(app).twice
    ensure
      RailsAiBridge.configuration.introspectors = original
    end
  end

  describe '.fetch_section' do
    it 'builds only the requested section when it is not cached yet' do
      schema_context = { app_name: 'Demo', schema: { tables: { 'users' => {} } } }

      allow(RailsAiBridge).to receive(:introspect).and_call_original
      introspector_instance = double('Introspector', call: schema_context)
      allow(RailsAiBridge::Introspector).to receive(:new).and_return(introspector_instance)
      allow(RailsAiBridge::Fingerprinter).to receive(:snapshot).with(app).and_return(fingerprint)

      result = described_class.fetch_section(:schema, app)

      expect(result).to eq(schema_context[:schema])
    end

    it 'reuses the cached section while ttl is valid and fingerprint is unchanged' do
      schema_context = { app_name: 'Demo', schema: { tables: { 'users' => {} } } }

      introspector_instance = double('Introspector', call: schema_context)
      allow(RailsAiBridge::Introspector).to receive(:new).and_return(introspector_instance)
      allow(RailsAiBridge::Fingerprinter).to receive(:snapshot).with(app).and_return(fingerprint)

      first = described_class.fetch_section(:schema, app)
      second = described_class.fetch_section(:schema, app)

      expect(first).to eq(schema_context[:schema])
      expect(second).to eq(schema_context[:schema])
    end
  end

  describe '.section_warnings (#373)' do
    before { allow(RailsAiBridge::Fingerprinter).to receive(:snapshot).with(app).and_return(fingerprint) }

    it 'keeps warnings hoisted out of a per-section read' do
      section_context = { models: { 'User' => {} }, warnings: ['models: eager load failed: LoadError: x'] }
      allow(RailsAiBridge::Introspector).to receive(:new).and_return(double('Introspector', call: section_context))

      described_class.fetch_section(:models, app)

      expect(described_class.section_warnings(%i[models schema], app)).to eq(['models: eager load failed: LoadError: x'])
    end

    it 'splits a full snapshot\'s warnings by section' do
      full_context = { models: {}, controllers: {}, warnings: ['models: m', 'controllers: c'] }
      allow(RailsAiBridge).to receive(:introspect).with(app).and_return(full_context)

      described_class.fetch(app)

      expect(described_class.section_warnings(%i[controllers], app)).to eq(['controllers: c'])
    end

    it 'returns an empty list for sections with no warnings or not yet cached' do
      expect(described_class.section_warnings(%i[models], app)).to eq([])
    end
  end

  describe 'fork safety' do
    it 'uses a stable cache key that does not depend on object_id' do
      app1 = double('App1', class: double(name: 'Rails::Application'))
      app2 = double('App2', class: double(name: 'Rails::Application'))
      allow(RailsAiBridge).to receive(:introspect).and_return(context)
      allow(RailsAiBridge::Fingerprinter).to receive(:snapshot).and_return(fingerprint)
      allow(RailsAiBridge::Fingerprinter::CachedSnapshot).to receive(:fetch).and_return(fingerprint)

      described_class.fetch(app1)

      # A new app object with the same class name and env should hit the same cache key
      result = described_class.fetch(app2)

      expect(result).to eq(context)
      # introspect should only be called once because both apps share the cache key
      expect(RailsAiBridge).to have_received(:introspect).once
    end

    it 'cache key includes class name and Rails env' do
      app_double = double('App', class: double(name: 'MyApp::Application'))

      key = described_class.send(:cache_key, app_double)

      expect(key).to include('MyApp::Application')
      expect(key).to include(Rails.env.to_s)
    end

    it 'cache key isolates same-class apps with different roots' do
      app1 = double('App1', class: double(name: 'Rails::Application'), root: '/srv/app1')
      app2 = double('App2', class: double(name: 'Rails::Application'), root: '/srv/app2')

      key1 = described_class.send(:cache_key, app1)
      key2 = described_class.send(:cache_key, app2)

      expect(key1).not_to eq(key2)
      expect(key1).to include('/srv/app1')
      expect(key2).to include('/srv/app2')
    end
  end
end
