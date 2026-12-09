# frozen_string_literal: true

require 'spec_helper'

# Regression coverage for issue #363: every generated file must use the detected
# test framework's command, and must not guess RSpec when the framework is unknown.
RSpec.describe 'Generated test commands across all formats' do
  def generated_text(framework, mode)
    RailsAiBridge.configuration.context_mode = mode
    context = RailsAiBridge.introspect.merge(tests: { framework: framework })
    Dir.mktmpdir do |dir|
      allow(RailsAiBridge.configuration).to receive(:output_dir_for).and_return(dir)
      RailsAiBridge::Serializers::ContextFileSerializer.new(context, fingerprint: 'a1b2c3d4e5f6', format: :all).call
      Dir.glob(File.join(dir, '**', '*'), File::FNM_DOTMATCH).select { |path| File.file?(path) }.map { |path| File.read(path) }.join("\n")
    end
  end

  around do |example|
    original = RailsAiBridge.configuration.context_mode
    example.run
  ensure
    RailsAiBridge.configuration.context_mode = original
  end

  %i[compact full].each do |mode|
    context "with context_mode #{mode}" do
      it 'uses bin/rails test and never bundle exec rspec for minitest apps' do
        text = generated_text('minitest', mode)
        expect(text).to include('bin/rails test')
        expect(text).not_to include('bundle exec rspec')
      end

      it 'uses bundle exec rspec for rspec apps' do
        text = generated_text('rspec', mode)
        expect(text).to include('bundle exec rspec')
        expect(text).not_to include('bin/rails test')
      end

      it 'does not guess a command when the framework is unknown' do
        text = generated_text('unknown', mode)
        expect(text).not_to include('bundle exec rspec')
        expect(text).not_to include('bin/rails test')
        expect(text).to include('confirm the command via `rails_get_test_info`')
      end
    end
  end
end
