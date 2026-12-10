# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Serializers::Providers::DevinCharCap do
  let(:max) { described_class::MAX_CHARS }

  it 'returns nil for nil content' do
    expect(described_class.truncate(nil)).to be_nil
  end

  it 'returns content at exactly the cap unchanged, without the suffix' do
    content = 'a' * max
    expect(described_class.truncate(content, suffix: "\n…")).to eq(content)
  end

  it 'cuts content over the cap to the cap when no suffix is given' do
    expect(described_class.truncate('a' * (max + 1))).to eq('a' * max)
  end

  it 'cuts content over the cap and appends the suffix' do
    expect(described_class.truncate('a' * (max + 1), suffix: "\n…")).to eq("#{'a' * max}\n…")
  end
end
