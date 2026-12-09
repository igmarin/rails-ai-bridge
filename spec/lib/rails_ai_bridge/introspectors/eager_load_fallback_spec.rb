# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspectors::EagerLoadFallback do
  let(:app) do
    double('Rails::Application', root: Rails.application.root,
                                 paths: Rails.application.paths,
                                 config: double('Rails::Configuration', eager_load: false))
  end

  describe '.call' do
    it 'returns no warnings when eager loading succeeds' do
      allow(app).to receive(:eager_load!)
      expect(described_class.call(app, section: 'controllers', dirs: [])).to eq([])
    end

    it 'skips eager_load! when the app already eager loads' do
      eager_app = double('Rails::Application', config: double('Rails::Configuration', eager_load: true))
      allow(eager_app).to receive(:eager_load!)

      described_class.call(eager_app, section: 'controllers', dirs: [])

      expect(eager_app).not_to have_received(:eager_load!)
    end

    it 'falls back to the given directories and warns on a ScriptError' do
      allow(app).to receive(:eager_load!).and_raise(LoadError, "cannot load such file -- x\nmore")
      loader = instance_double(Zeitwerk::Loader)
      allow(Rails.autoloaders).to receive(:main).and_return(loader)
      allow(loader).to receive(:eager_load_dir).and_raise(SyntaxError, 'still broken')

      warnings = described_class.call(app, section: 'controllers', dirs: %w[/a /b])

      expect(warnings).to eq(['eager load failed: LoadError: cannot load such file -- x'])
      expect(loader).to have_received(:eager_load_dir).twice
    end
  end
end
