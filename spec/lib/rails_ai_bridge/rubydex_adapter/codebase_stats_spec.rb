# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::RubydexAdapter.const_get(:CodebaseStats) do
  subject(:stats) { described_class.new(graph, serializer: serializer, method_counter: method_counter) }

  let(:declarations) { [double('class_decl'), double('module_decl'), double('other_decl')] }
  let(:serializer) { instance_double(RailsAiBridge::RubydexAdapter::Serializer) }
  let(:method_counter) { instance_double(RailsAiBridge::RubydexAdapter::MethodCounter, count: 4) }
  let(:graph) do
    double('graph', declarations: declarations, documents: %w[a.rb b.rb],
                    constant_references: [1, 2, 3], method_references: [1])
  end

  before do
    types = %w[class module constant]
    declarations.zip(types) do |decl, type|
      allow(serializer).to receive(:declaration_type).with(decl).and_return(type)
    end
  end

  describe '#to_h' do
    it 'computes every statistic in order' do
      expect(stats.to_h).to eq(
        total_files: 2,
        total_declarations: 3,
        total_classes: 1,
        total_modules: 1,
        total_methods: 4,
        total_constant_references: 3,
        total_method_references: 1
      )
      expect(stats.to_h.keys.first).to eq(:total_files)
      expect(method_counter).to have_received(:count).with(declarations).twice
    end

    it 'returns 0 for reference counts the graph does not support' do
      graph = double('graph', declarations: [], documents: [])
      result = described_class.new(graph, serializer: serializer, method_counter: method_counter).to_h

      expect(result).to include(total_constant_references: 0, total_method_references: 0)
    end

    it 'returns 0 when counting references raises' do
      allow(graph).to receive(:constant_references).and_raise(StandardError, 'boom')

      expect(stats.to_h[:total_constant_references]).to eq(0)
    end

    it 'propagates errors from graph declarations' do
      allow(graph).to receive(:declarations).and_raise(StandardError, 'boom')

      expect { stats.to_h }.to raise_error(StandardError, 'boom')
    end
  end
end
