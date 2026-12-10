# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspectors::ModelSemanticEnrichment::RelatedModels do
  subject(:related_models) { described_class.new(adapter, excluded: excluded) }

  let(:adapter) { instance_double(RailsAiBridge::RubydexAdapter) }
  let(:excluded) { ->(_name) { false } }

  describe '#call' do
    context 'when the model has no related classes' do
      before do
        allow(adapter).to receive(:ancestors).with('User').and_return(['User'])
        allow(adapter).to receive(:descendants).with('User').and_return([])
      end

      it 'returns nil' do
        expect(related_models.call('User')).to be_nil
      end
    end

    context 'when the index is empty' do
      before do
        allow(adapter).to receive_messages(ancestors: [], descendants: [])
      end

      it 'returns nil' do
        expect(related_models.call('User')).to be_nil
      end
    end

    context 'with an exclusion predicate' do
      let(:excluded) { ->(name) { name == 'Secret' } }

      before do
        allow(adapter).to receive(:ancestors).with('User').and_return(%w[User ApplicationRecord])
        allow(adapter).to receive(:descendants).with('ApplicationRecord').and_return(%w[User Post Secret])
        allow(adapter).to receive(:descendants).with('User').and_return(%w[Admin Secret])
      end

      it 'drops excluded names and the model itself' do
        expect(related_models.call('User')).to eq(%w[Admin Post])
      end
    end
  end

  describe '.noise?' do
    it 'treats core Ruby names as noise' do
      expect(described_class.noise?('Object')).to be(true)
    end

    it 'treats rubydex singleton names as noise' do
      expect(described_class.noise?('Post::<Post>')).to be(true)
    end

    it 'keeps regular class names' do
      expect(described_class.noise?('Post')).to be(false)
    end
  end
end
