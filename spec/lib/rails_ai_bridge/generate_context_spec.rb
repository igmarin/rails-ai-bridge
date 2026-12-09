# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'RailsAiBridge.generate_context caching' do
  let(:fake_app) do
    instance_double(Rails::Application,
                    root: Pathname.new(Dir.mktmpdir('generate-context-cache-')),
                    config: double('Rails::Configuration', eager_load: true),
                    eager_load!: nil,
                    paths: {})
  end
  let(:introspector) { instance_double(RailsAiBridge::Introspector, call: { app_name: 'Fake' }) }
  let(:serializer) { instance_double(RailsAiBridge::Serializers::ContextFileSerializer, call: { written: [], skipped: [] }) }

  before do
    RailsAiBridge::ContextProvider.reset!
    allow(RailsAiBridge::Introspector).to receive(:new).with(fake_app).and_return(introspector)
    allow(RailsAiBridge::Serializers::ContextFileSerializer).to receive(:new).and_return(serializer)
  end

  after do
    RailsAiBridge::ContextProvider.reset!
    FileUtils.remove_entry(fake_app.root) if fake_app.root&.exist?
  end

  it 'skips introspection on an unchanged rerun in the same process' do
    allow(RailsAiBridge::Fingerprinter).to receive(:snapshot).with(fake_app).and_return('same')

    2.times { RailsAiBridge.generate_context(fake_app) }

    expect(introspector).to have_received(:call).once
  end

  it 're-introspects when the source fingerprint changed, even inside the snapshot TTL' do
    allow(RailsAiBridge::Fingerprinter).to receive(:snapshot).with(fake_app).and_return('before', 'after')

    2.times { RailsAiBridge.generate_context(fake_app) }

    expect(introspector).to have_received(:call).twice
  end
end
