# frozen_string_literal: true

require 'spec_helper'

# Regression coverage for issue #364: generated guidance uses plain statements
# with reasons, and gem-specific warnings only for gems the app uses.
RSpec.describe 'Generated guidance register across all formats' do
  def generated_text(mode, gems: nil)
    RailsAiBridge.configuration.context_mode = mode
    context = RailsAiBridge.introspect
    context = context.merge(gems: gems) if gems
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
      it 'contains no pressure words' do
        expect(generated_text(mode)).not_to match(/\b(Always|ALWAYS|Never|NEVER|MUST|Strictly|forbidden|definitive)\b/)
      end

      it 'keeps lowercase "never" only on security rules that state a reason' do
        generated_text(mode).each_line.grep(/\bnever\b/).each do |line|
          expect(line).to include('params').and include('a request could')
        end
      end

      it 'omits ransack and pg_search warnings when those gems are absent' do
        text = generated_text(mode, gems: { notable_gems: [{ name: 'devise', category: 'auth' }] })
        expect(text).not_to include('ransackable_attributes')
        expect(text).not_to include('`pg_search` scopes')
      end
    end
  end

  # Key Considerations (where the gem notes live) is rendered by compact provider serializers only.
  it 'includes ransack and pg_search warnings in compact output when those gems are present' do
    text = generated_text(:compact, gems: { notable_gems: [{ name: 'ransack', category: 'search' },
                                                           { name: 'pg_search', category: 'search' }] })
    expect(text).to include('ransackable_attributes').and include('`pg_search` scopes')
  end
end
