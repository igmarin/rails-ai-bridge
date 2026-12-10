# frozen_string_literal: true

require 'spec_helper'

RSpec.describe RailsAiBridge::Introspectors::ModelIntrospector::MethodExtractor do
  subject(:extractor) { described_class.new(model) }

  let(:model) do
    Class.new(ApplicationRecord) do
      40.times do |index|
        suffix = format('%02d', index)
        define_singleton_method(:"custom_class_#{suffix}") { suffix }
        define_method(:"custom_#{suffix}") { suffix }
      end

      define_singleton_method(:_private_hook) { nil }
      define_singleton_method(:autosave_associated_records_for_posts) { nil }
      define_method(:_private_hook) { nil }
      define_method(:autosave_associated_records_for_posts) { nil }
      define_method(:validate_associated_records_for_posts) { nil }
    end
  end

  describe '#extract_class_methods' do
    it 'returns the first 30 custom class methods, sorted, as strings' do
      expect(extractor.extract_class_methods).to eq((0..29).map { |i| format('custom_class_%02d', i) })
    end

    it 'excludes names starting with _ or autosave' do
      expect(extractor.extract_class_methods).to all(satisfy { |name| !name.start_with?('_', 'autosave') })
    end
  end

  describe '#extract_instance_methods' do
    it 'returns the first 30 custom instance methods, sorted, as strings' do
      expect(extractor.extract_instance_methods).to eq((0..29).map { |i| format('custom_%02d', i) })
    end

    it 'excludes names starting with _, autosave or validate_associated' do
      expect(extractor.extract_instance_methods)
        .to all(satisfy { |name| !name.start_with?('_', 'autosave', 'validate_associated') })
    end
  end

  context 'when the model raises' do
    let(:model) { double('Model') }

    before do
      allow(model).to receive(:methods).and_raise(StandardError)
      allow(model).to receive(:instance_methods).and_raise(StandardError)
    end

    it 'returns [] for class methods' do
      expect(extractor.extract_class_methods).to eq([])
    end

    it 'returns [] for instance methods' do
      expect(extractor.extract_instance_methods).to eq([])
    end
  end
end
