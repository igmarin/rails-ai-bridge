# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspector::WarningsHoister do
  it 'moves section warnings to a prefixed top-level list' do
    results = { models: { 'User' => {}, warnings: ['eager load failed'] } }
    expect(described_class.call(results)).to eq(
      models: { 'User' => {} }, warnings: ['models: eager load failed']
    )
  end

  it 'hoists warnings from several sections in section order' do
    results = { models: { warnings: ['m'] }, routes: { warnings: %w[r1 r2] } }
    expect(described_class.call(results)[:warnings]).to eq(['models: m', 'routes: r1', 'routes: r2'])
  end

  it 'returns the results unchanged when no section warned' do
    results = { models: { 'User' => {} } }
    output = described_class.call(results)
    expect(output).to eq(results)
    expect(output).not_to have_key(:warnings)
  end

  it 'passes non-Hash sections through untouched' do
    results = { list: %w[a b], text: 'plain', models: { warnings: ['m'] } }
    output = described_class.call(results)
    expect(output[:list]).to eq(%w[a b])
    expect(output[:text]).to eq('plain')
  end

  it 'wraps a scalar warning in a list' do
    expect(described_class.call(models: { warnings: 'x' })[:warnings]).to eq(['models: x'])
  end

  it 'does not mutate frozen input' do
    section = { 'User' => {}, warnings: ['w'].freeze }.freeze
    results = { models: section }.freeze
    expect { described_class.call(results) }.not_to raise_error
    expect(section[:warnings]).to eq(['w'])
  end
end
