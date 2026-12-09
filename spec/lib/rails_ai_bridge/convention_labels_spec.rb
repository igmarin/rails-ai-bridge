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

  # The context-file formatter still keeps its own copy until the serializer lane points it here;
  # this guards the two from drifting apart meanwhile.
  it 'matches the conventions formatter copy' do
    formatter = RailsAiBridge::Serializers::Formatters::Sections::ConventionsFormatter
    expect(formatter::ARCH_LABELS).to eq(described_class::ARCHITECTURE)
    expect(formatter::PATTERN_LABELS).to eq(described_class::PATTERNS)
  end
end
