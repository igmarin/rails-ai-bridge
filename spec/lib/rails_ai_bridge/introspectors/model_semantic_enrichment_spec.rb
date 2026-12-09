# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspectors::ModelSemanticEnrichment do
  let(:dummy_class) do
    Class.new do
      include RailsAiBridge::Introspectors::ModelSemanticEnrichment

      def config
        @config ||= begin
          cfg = Struct.new(:rubydex_available?, :excluded_models, :excluded_tables, keyword_init: true).new(
            rubydex_available?: true,
            excluded_models: [],
            excluded_tables: []
          )
          def cfg.excluded_table?(table_name)
            Array(excluded_tables).any? do |pattern|
              RailsAiBridge::ExclusionHelper.table_pattern_match?(pattern.to_s, table_name.to_s)
            end
          end
          cfg
        end
      end
    end
  end

  let(:instance) { dummy_class.new }
  let(:model) { double('Model', name: 'User') }
  let(:adapter) { instance_double(RailsAiBridge::RubydexAdapter) }

  before do
    allow(RailsAiBridge::RubydexAdapter).to receive(:instance).and_return(adapter)
  end

  describe '#extract_semantic_data' do
    it 'returns empty hash if rubydex is not available' do
      allow(instance.config).to receive(:rubydex_available?).and_return(false)
      expect(instance.send(:extract_semantic_data, model)).to eq({})
    end

    it 'returns semantic data' do
      decl = { type: 'class', definitions: [1, 2], ancestors: ['ApplicationRecord'], descendants: [] }
      allow(adapter).to receive(:get_declaration).with('User').and_return(decl)
      allow(adapter).to receive(:ancestors).with('User').and_return(['ApplicationRecord'])
      allow(adapter).to receive(:descendants).with('ApplicationRecord').and_return(%w[User Post])
      allow(adapter).to receive(:descendants).with('User').and_return([])

      result = instance.send(:extract_semantic_data, model)
      expect(result[:semantic_summary]).to include('class with 2 definitions', 'inherits from ApplicationRecord')
      expect(result[:similar_models]).to eq(['Post'])
      expect(result[:complexity_score]).to eq(5) # 2*2 + 1 + 0 = 5
    end
  end

  describe '#extract_semantic_summary' do
    it 'returns nil if declaration is not found' do
      allow(adapter).to receive(:get_declaration).with('User').and_return(nil)
      expect(instance.send(:extract_semantic_summary, model)).to be_nil
    end

    it 'handles errors gracefully' do
      allow(adapter).to receive(:get_declaration).and_raise(StandardError)
      expect(instance.send(:extract_semantic_summary, model)).to be_nil
    end

    it 'formats summary with subclasses' do
      decl = { type: 'class', descendants: %w[Admin Guest] }
      allow(adapter).to receive(:get_declaration).with('User').and_return(decl)
      summary = instance.send(:extract_semantic_summary, model)
      expect(summary).to include('2 subclasses')
    end
  end

  describe '#find_similar_models' do
    it 'returns nil if no similar models found' do
      allow(adapter).to receive_messages(ancestors: [], descendants: [])
      expect(instance.send(:find_similar_models, model)).to be_nil
    end

    it 'omits similar models whose table is excluded even when the class is not' do
      instance.config.excluded_tables << 'patient_records'
      allow(adapter).to receive(:ancestors).with('User').and_return(['ApplicationRecord'])
      allow(adapter).to receive(:descendants).with('ApplicationRecord').and_return(%w[User Post PatientRecord])
      allow(adapter).to receive(:descendants).with('User').and_return([])

      expect(instance.send(:find_similar_models, model)).to eq(['Post'])
    end

    it 'omits rubydex-decorated names for an excluded table' do
      instance.config.excluded_tables << 'patient_records'
      allow(adapter).to receive(:ancestors).with('User').and_return(['ApplicationRecord'])
      allow(adapter).to receive(:descendants).with('ApplicationRecord').and_return(['User', 'PatientRecord::<PatientRecord>'])
      allow(adapter).to receive(:descendants).with('User').and_return([])

      expect(instance.send(:find_similar_models, model)).to be_nil
    end

    it 'handles errors gracefully' do
      allow(adapter).to receive(:ancestors).and_raise(StandardError)
      expect(instance.send(:find_similar_models, model)).to be_nil
    end
  end

  describe '#calculate_complexity_score' do
    it 'returns nil if declaration is not found' do
      allow(adapter).to receive(:get_declaration).with('User').and_return(nil)
      expect(instance.send(:calculate_complexity_score, model)).to be_nil
    end

    it 'handles errors gracefully' do
      allow(adapter).to receive(:get_declaration).and_raise(StandardError)
      expect(instance.send(:calculate_complexity_score, model)).to be_nil
    end

    it 'calculates score with nil definitions, ancestors, and descendants' do
      decl = { type: 'class' }
      allow(adapter).to receive(:get_declaration).with('User').and_return(decl)
      expect(instance.send(:calculate_complexity_score, model)).to eq(0)
    end
  end

  describe '#extract_semantic_summary edge cases' do
    it 'handles nil definitions, ancestors, and descendants' do
      decl = { type: 'class' }
      allow(adapter).to receive(:get_declaration).with('User').and_return(decl)
      summary = instance.send(:extract_semantic_summary, model)
      expect(summary).to eq('class with 0 definitions')
    end

    it 'includes ancestors when present' do
      decl = { type: 'class', ancestors: ['ApplicationRecord'] }
      allow(adapter).to receive(:get_declaration).with('User').and_return(decl)
      summary = instance.send(:extract_semantic_summary, model)
      expect(summary).to include('inherits from ApplicationRecord')
    end
  end

  describe 'per-run memoization (#370: was quadratic in model count)' do
    let(:post) { double('Model', name: 'Post') }

    before do
      allow(adapter).to receive(:ancestors).with('User').and_return(%w[User ApplicationRecord Object])
      allow(adapter).to receive(:ancestors).with('Post').and_return(%w[Post ApplicationRecord Object])
      allow(adapter).to receive(:descendants).with('ApplicationRecord').and_return(%w[ApplicationRecord User Post])
      allow(adapter).to receive(:descendants).with('Object').and_return(%w[ApplicationRecord User Post Widget])
      allow(adapter).to receive(:descendants).with('User').and_return(%w[User Admin])
      allow(adapter).to receive(:descendants).with('Post').and_return(%w[Post])
    end

    it 'looks up descendants of a shared ancestor once across models' do
      instance.send(:find_similar_models, model)
      instance.send(:find_similar_models, post)

      expect(adapter).to have_received(:descendants).with('ApplicationRecord').once
    end

    it 'never expands core ancestors such as Object (#373)' do
      instance.send(:find_similar_models, model)

      expect(adapter).not_to have_received(:descendants).with('Object')
    end

    it 'runs the exclusion check once per related name across models' do
      allow(RailsAiBridge::ExclusionHelper).to receive(:excluded_class_or_table?).and_call_original
      instance.send(:find_similar_models, model)
      instance.send(:find_similar_models, post)

      expect(RailsAiBridge::ExclusionHelper).to have_received(:excluded_class_or_table?)
        .with('Admin', anything).once
    end

    it 'merges own subclasses with siblings, dropping self and ancestors, sorted (#373)' do
      expect(instance.send(:find_similar_models, model)).to eq(%w[Admin Post])
      expect(instance.send(:find_similar_models, post)).to eq(%w[User])
    end

    it 'drops core classes and rubydex singleton names from the result (#373)' do
      allow(adapter).to receive(:descendants).with('ApplicationRecord')
                                             .and_return(%w[User Post BasicObject Class Kernel Module Post::<Post>])

      expect(instance.send(:find_similar_models, model)).to eq(%w[Admin Post])
    end

    it 'keeps the 10-name cap correct when the model itself sorts among the first siblings' do
      siblings = %w[A B C D E F G H I J K].map { |letter| "#{letter}Model" }
      allow(adapter).to receive(:descendants).with('ApplicationRecord').and_return(siblings + ['BModel'])
      allow(adapter).to receive(:descendants).with('Object').and_return([])
      allow(adapter).to receive(:ancestors).with('BModel').and_return(%w[BModel ApplicationRecord Object])
      allow(adapter).to receive(:descendants).with('BModel').and_return(%w[BModel AaSub])

      result = instance.send(:find_similar_models, double('Model', name: 'BModel'))
      expect(result).to eq(%w[AModel AaSub CModel DModel EModel FModel GModel HModel IModel JModel])
    end

    it 'fetches the rubydex declaration once per model for summary and complexity' do
      allow(adapter).to receive(:get_declaration).with('User').and_return({ type: 'class', definitions: [{}] })
      instance.send(:extract_semantic_data, model)

      expect(adapter).to have_received(:get_declaration).with('User').once
    end
  end

  describe '#find_similar_models with many results' do
    it 'caps at 10 results' do
      many = (1..15).map { |i| "Model#{i}" }
      allow(adapter).to receive(:ancestors).with('User').and_return(['ApplicationRecord'])
      allow(adapter).to receive(:descendants).with('ApplicationRecord').and_return(['User'] + many)
      allow(adapter).to receive(:descendants).with('User').and_return([])

      result = instance.send(:find_similar_models, model)
      expect(result).to be_an(Array)
      expect(result.size).to eq(10)
    end
  end
end
