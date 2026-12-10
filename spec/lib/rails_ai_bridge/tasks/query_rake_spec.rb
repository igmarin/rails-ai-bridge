# frozen_string_literal: true

require 'spec_helper'
require 'rake'
require_relative '../../../support/rake_spec_helpers'

RSpec.describe 'ai:query rake task (#378)' do
  include RakeSpecHelpers

  let(:task_path) { File.expand_path('../../../../lib/rails_ai_bridge/tasks/rails_ai_bridge.rake', __dir__) }
  let!(:original_rake_application) { Rake.application }
  let(:environment) { Rake::Task[:environment] }

  before do
    Rake.application = Rake::Application.new
    Rake::Task.define_task(:environment)
    load task_path
    allow(environment).to receive(:invoke)
  end

  after { Rake.application = original_rake_application }

  def invoke(section)
    Rake::Task['ai:query'].invoke(section)
  end

  it 'is defined through the main rake file the engine loads' do
    expect(Rake::Task.task_defined?('ai:query')).to be true
  end

  it 'boots the app and prints the tool text' do
    with_env('FORMAT' => nil, 'STATIC' => nil) do
      expect { invoke('routes') }.to output(/users/).to_stdout
    end
    expect(environment).to have_received(:invoke)
  end

  it 'aborts with the valid sections on an unknown section, before booting' do
    expect do
      expect { invoke('nope') }.to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
    end.to output(/Valid sections: schema, models/).to_stderr
    expect(environment).not_to have_received(:invoke)
  end

  it 'skips the boot with STATIC=1 and prints JSON' do
    with_env('FORMAT' => 'json', 'STATIC' => '1') do
      expect { invoke('schema') }.to output(/"tables"/).to_stdout
    end
    expect(environment).not_to have_received(:invoke)
  end
end
