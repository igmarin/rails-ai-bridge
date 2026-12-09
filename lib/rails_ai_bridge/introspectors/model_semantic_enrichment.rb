# frozen_string_literal: true

module RailsAiBridge
  module Introspectors
    # Mixin that adds rubydex-powered semantic analysis helpers
    # to {ModelIntrospector}. Extracted to keep the main class
    # within the Metrics/ClassLength budget.
    module ModelSemanticEnrichment
      private

      # Extracts semantic analysis data from rubydex when available.
      #
      # @param model [Class] ActiveRecord model class
      # @return [Hash] semantic data including summary, similar models, and complexity
      def extract_semantic_data(model)
        return {} unless config.rubydex_available?

        data = {}
        data[:semantic_summary] = extract_semantic_summary(model)
        data[:similar_models] = find_similar_models(model)
        data[:complexity_score] = calculate_complexity_score(model)
        data.compact
      end

      # Generates a semantic summary of the model from rubydex analysis.
      #
      # @param model [Class] ActiveRecord model class
      # @return [String, nil] human-readable summary
      # :reek:FeatureEnvy -- formats the declaration hash rubydex returns
      def extract_semantic_summary(model)
        decl = semantic_declaration(model)
        return nil unless decl

        parts = []
        parts << "#{decl[:type]} with #{decl[:definitions]&.size || 0} definitions"
        parts << "inherits from #{decl[:ancestors]&.first}" if decl[:ancestors]&.any?
        parts << "#{decl[:descendants]&.size} subclasses" if decl[:descendants]&.any?
        parts.join(', ')
      rescue StandardError
        nil
      end

      # Finds semantically similar models using rubydex ancestor/descendant relationships.
      #
      # @param model [Class] ActiveRecord model class
      # @return [Array<String>, nil] names of similar models
      def find_similar_models(model)
        @related_models ||= RelatedModels.new(RubydexAdapter.instance, excluded: method(:excluded_related_model?))
        @related_models.call(model.name)
      rescue StandardError
        nil
      end

      # Rubydex declaration for +model+, fetched once per run and shared by
      # the summary and complexity helpers.
      #
      # @param model [Class]
      # @return [Hash, nil]
      def semantic_declaration(model)
        @semantic_declarations ||= {}
        name = model.name
        return @semantic_declarations[name] if @semantic_declarations.key?(name)

        @semantic_declarations[name] = RubydexAdapter.instance.get_declaration(name)
      end

      # Calculates a complexity score for the model based on rubydex analysis.
      #
      # Score is derived from: number of definitions, ancestors, and descendants.
      #
      # @param model [Class] ActiveRecord model class
      # @return [Integer, nil] complexity score (higher = more complex)
      # :reek:FeatureEnvy -- scores the declaration hash rubydex returns
      def calculate_complexity_score(model)
        decl = semantic_declaration(model)
        return nil unless decl

        score = 0
        score += (decl[:definitions]&.size || 0) * 2
        score += decl[:ancestors]&.size || 0
        score += (decl[:descendants]&.size || 0) * 3
        score
      rescue StandardError
        nil
      end

      # @param name [String]
      # @return [Boolean]
      def excluded_related_model?(name)
        ExclusionHelper.excluded_class_or_table?(name, config)
      end
    end
  end
end
