# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::ConventionLabels do
  it 'labels known architecture and pattern keys' do
    expect(described_class.architecture('hotwire')).to eq('Hotwire (Turbo + Stimulus)')
    expect(described_class.pattern('sti')).to eq('Single Table Inheritance (STI)')
  end

  it 'humanizes unknown keys' do
    expect(described_class.architecture('event_sourcing')).to eq('Event sourcing')
    expect(described_class.pattern('soft_lock')).to eq('Soft lock')
  end

  it 'is the table rails_get_conventions uses (old constant names kept)' do
    formatter = RailsAiBridge::Tools::GetConventions::ResponseFormatter
    expect(formatter::ARCH_LABELS).to be(described_class::ARCHITECTURE)
    expect(formatter::PATTERN_LABELS).to be(described_class::PATTERNS)
  end

  it 'is the table the context-file conventions formatter uses' do
    formatter = RailsAiBridge::Serializers::Formatters::Sections::ConventionsFormatter
    output = formatter.new({ conventions: { architecture: %w[hotwire event_sourcing], patterns: %w[sti] } }).call

    expect(output).to include('- Hotwire (Turbo + Stimulus)', '- Event sourcing', '- Single Table Inheritance (STI)')
  end

  { ARCH_LABELS: :ARCHITECTURE, PATTERN_LABELS: :PATTERNS }.each do |old_name, table|
    it "keeps the 5.5.0 ConventionsFormatter::#{old_name}, deprecated" do
      allow(RailsAiBridge.deprecator).to receive(:warn)
      formatter = RailsAiBridge::Serializers::Formatters::Sections::ConventionsFormatter

      expect(formatter.const_get(old_name)).to be(described_class.const_get(table))
      expect(RailsAiBridge.deprecator).to have_received(:warn)
        .with(/ConventionsFormatter::#{old_name} is deprecated! Use RailsAiBridge::ConventionLabels::#{table}/, anything)
    end
  end
end
